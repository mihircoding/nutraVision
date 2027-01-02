import SwiftUI
import UIKit

struct SignUpView: View {
    /// UI tests launch with -UITests: iOS's strong-password suggestion for `.newPassword` swallows
    /// their typed keystrokes, leaving one character in the field.
    private static var passwordContentType: UITextContentType {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-UITests") { return .password }
        #endif
        return .newPassword
    }

    @State private var role: Role = .patient
    @State private var fullName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var specialty = ""
    @State private var license = ""
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?

    private var passwordError: String? {
        password.isEmpty || password.count >= 8 ? nil : "Use at least 8 characters."
    }
    private var valid: Bool {
        isFilled(fullName) && email.contains("@") && password.count >= 8
            && (role == .patient || (isFilled(specialty) && isFilled(license)))
    }
    private func isFilled(_ text: String) -> Bool { !text.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Form {
            Picker("I am a", selection: $role) {
                Text("Patient").tag(Role.patient)
                Text("Doctor").tag(Role.doctor)
            }
            .pickerStyle(.segmented)
            Section {
                TextField("Full name", text: $fullName).textContentType(.name)
                TextField("Email", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Password (8+ characters)", text: $password).textContentType(Self.passwordContentType)
                if let passwordError { Text(passwordError).foregroundStyle(Theme.bad).font(.footnote) }
            }
            if role == .doctor {
                Section("Credentials") {
                    TextField("Specialty", text: $specialty)
                    TextField("License #", text: $license).textInputAutocapitalization(.characters).autocorrectionDisabled()
                }
            }
            if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            if let notice { Text(notice).font(.footnote) }
            Button {
                Task { await signUp() }
            } label: {
                if busy { ProgressView() } else { Text("Create account") }
            }
            .disabled(busy || !valid)
            Section {
                NavigationLink("How NutraVision uses your data") { PrivacyView() }
            } footer: {
                Text("NutraVision is not medical advice. Talk to your doctor before changing your diet or making medical decisions.")
            }
        }
        .navigationTitle("Create account")
    }

    private func signUp() async {
        busy = true
        error = nil
        notice = nil
        let email = email.trimmingCharacters(in: .whitespaces)
        do {
            try await Backend.shared.signUp(email: email, password: password,
                                            fullName: fullName.trimmingCharacters(in: .whitespaces), role: role,
                                            specialty: role == .doctor ? specialty.trimmingCharacters(in: .whitespaces) : nil,
                                            license: role == .doctor ? license.trimmingCharacters(in: .whitespaces) : nil)
            if Backend.shared.userId == nil {
                notice = "Check your email to confirm your account, then sign in."
            }
        } catch {
            self.error = error.localizedDescription
        }
        busy = false
    }
}
