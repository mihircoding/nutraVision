import SwiftUI

/// The only place Apple Health permission is requested, here and in `HealthReadingsSection`.
struct AppleHealthView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var busy = false
    @State private var message: String?
    @State private var error: String?

    private var health: HealthSync { HealthSync.shared }

    var body: some View {
        List {
            Section {
                if !HealthSync.isAvailable {
                    Text("Apple Health is not available on this device.").foregroundStyle(.secondary)
                } else if health.isConnected {
                    Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                    Button("Sync now") {
                        run {
                            try await HealthSync.shared.requestAccess()  // shows nothing unless this iPhone never asked, like a new one
                            try await sync()
                        }
                    }
                    .disabled(busy)
                    if !health.canSave {
                        Text("Saving to Apple Health is off, so the food and weight you log stay in NutraVision only.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Button("Connect Apple Health") {
                        run {
                            try await HealthSync.shared.requestAccess()
                            try await sync()
                        }
                    }
                    .disabled(busy)
                }
                if busy { ProgressView() }
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            } footer: {
                Text("Imports workouts and weight, shows today's steps and active energy, and saves the food and weight you log to Apple Health.")
            }
            if HealthSync.isAvailable {
                HealthReadingsSection()
                Section("If something is missing") {
                    Text("In the Health app, tap your picture, then Apps > NutraVision, and turn on what you want to share.")
                        .font(.footnote)
                    if let url = URL(string: "x-apple-health://") {
                        Button("Open the Health app") { openURL(url) }
                    }
                }
            }
        }
        .navigationTitle("Apple Health")
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        error = nil
        message = nil
        Task {
            defer { busy = false }
            do { try await work() } catch { self.error = error.localizedDescription }
        }
    }

    private func sync() async throws {
        guard let userId = Backend.shared.userId else { return }
        try await HealthSync.shared.importNew(userId: userId) { try await app.adoptImported($0, userId: userId) }
        try? await app.reloadToday()
        message = "Synced just now."
    }
}
