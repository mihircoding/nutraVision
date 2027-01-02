import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// The 6-digit code and its button; used at sign-in and when turning two-step sign-in on.
private struct CodeEntry: View {
    let title: String
    let submit: (String) async throws -> Void

    @State private var code = ""
    @State private var busy = false
    @State private var error: String?

    private var digits: String { code.filter { ("0"..."9").contains($0) } }

    var body: some View {
        TextField("6-digit code", text: $code)
            .keyboardType(.numberPad).textContentType(.oneTimeCode)
            .font(.title3.monospacedDigit())
        if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
        Button {
            Task { await send() }
        } label: {
            if busy { ProgressView() } else { Text(title) }
        }
        .disabled(busy || digits.count != 6)
    }

    private func send() async {
        busy = true
        error = nil
        do {
            try await submit(digits)
        } catch {
            self.error = error.localizedDescription
                + (error is BackendError ? " Codes change every 30 seconds: try the newest one." : "")
            code = ""
        }
        busy = false
    }
}

/// Between the password and the app, for a doctor who turned two-step sign-in on.
struct SecondStepView: View {
    @Environment(AppModel.self) private var app
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CodeEntry(title: "Continue") { code in
                        if let factor = try await Backend.shared.secondStepFactor() {
                            try await Backend.shared.confirmSecondStep(factorId: factor, code: code)
                        }  // otherwise it was turned off meanwhile, and the refresh lets them in
                        await app.refresh()
                    }
                } header: {
                    Text("Enter your sign-in code")
                } footer: {
                    Text("Open the app that makes your NutraVision codes, such as Passwords or an authenticator app. Lost it? Email nutravision7@gmail.com. We'll check that it's you before we reset it.")
                }
                Section {
                    Button("Sign out", role: .destructive) {
                        Task {
                            do { try await Backend.shared.signOut() } catch { self.error = error.localizedDescription }
                        }
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
                }
            }
            .navigationTitle("Two-step sign-in")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// More > Two-step sign-in: turns it on or off.
struct SecondStepSettingsView: View {
    @Environment(\.openURL) private var openURL
    @State private var factorId: String?
    @State private var setup: Backend.SecondStepSetup?
    @State private var loaded = false
    @State private var busy = false
    @State private var error: String?
    @State private var confirmingOff = false
    @State private var copied = false

    var body: some View {
        List {
            if let error { Section { InlineError(message: error) { Task { await load() } } } }
            if !loaded {
                ProgressView().frame(maxWidth: .infinity)
            } else if let factorId {
                Section {
                    Label("On", systemImage: "checkmark.shield.fill").foregroundStyle(Theme.good)
                    Button("Turn off", role: .destructive) { confirmingOff = true }.disabled(busy)
                } footer: {
                    Text("Signing in takes your password and a code. Without the code, nobody can see your patients.")
                }
                .confirmationDialog("Turn off two-step sign-in?", isPresented: $confirmingOff, titleVisibility: .visible) {
                    Button("Turn off", role: .destructive) { perform { try await Backend.shared.turnOffSecondStep(factorId: factorId) } }
                } message: {
                    Text("Anyone with your password could then see your patients.")
                }
            } else if let setup {
                steps(setup)
            } else if error == nil {
                Section {
                    Button("Turn on") {
                        busy = true
                        Task {
                            do { setup = try await Backend.shared.startSecondStepSetup() } catch { self.error = error.localizedDescription }
                            busy = false
                        }
                    }
                    .disabled(busy)
                } footer: {
                    Text("Adds a 6-digit code to your sign-in, so a stolen password isn't enough to see your patients. The iPhone's Passwords app can make the codes, or any authenticator app.")
                }
            }
        }
        .navigationTitle("Two-step sign-in")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
    }

    @ViewBuilder
    private func steps(_ setup: Backend.SecondStepSetup) -> some View {
        Section {
            if let link = setup.link {
                Button("Add to Passwords or another app") {
                    openURL(link) { opened in
                        if !opened { error = "No app on this iPhone opened the key. Copy it into your authenticator app instead." }
                    }
                }
                if let image = Self.qrCode(link.absoluteString) {
                    Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(maxWidth: 180)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("QR code for an authenticator app on another device")
                }
            }
            Text(setup.key).font(.footnote.monospaced()).textSelection(.enabled)
                .accessibilityIdentifier("two-step-key")
            Button(copied ? "Copied" : "Copy key") {
                // Gone from the clipboard after two minutes, and never on the user's other devices.
                UIPasteboard.general.setItems([["public.utf8-plain-text": setup.key]],
                                              options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
                copied = true
            }
        } header: {
            Text("1. Add NutraVision to your code app")
        } footer: {
            Text("Use a code app that is backed up, such as Passwords with iCloud. If you lose it, we have to check who you are before you can sign in again. Don't share the key.")
        }
        Section("2. Enter the code it shows") {
            CodeEntry(title: "Confirm and turn on") { code in
                try await Backend.shared.confirmSecondStep(factorId: setup.factorId, code: code)
                self.setup = nil
                await load()
            }
        }
    }

    private func load() async {
        do {
            factorId = try await Backend.shared.secondStepFactor()
            error = nil
            loaded = true
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
            loaded = true
        }
    }

    private func perform(_ action: @escaping () async throws -> Void) {
        busy = true
        Task {
            do {
                try await action()
                await load()
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    private static func qrCode(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}
