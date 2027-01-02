import SwiftUI

/// Signs out, after a warning when something hasn't synced yet: signing out removes the copy on this iPhone.
struct SignOutButton: View {
    /// Gets a failure to show. Signing out itself works without a connection.
    var onError: (String) -> Void = { _ in }

    @Environment(AppModel.self) private var app
    @State private var confirming = false
    @State private var syncing = false
    private var unsynced: Int { DiarySync.shared.changes.count }

    var body: some View {
        Button(role: .destructive) {
            if unsynced > 0 { confirming = true } else { signOut() }
        } label: {
            HStack {
                Text("Sign out")
                if syncing { Spacer(); ProgressView() }
            }
        }
        .disabled(syncing)
        .alert(unsynced == 1 ? "1 change hasn't synced" : "\(unsynced) changes haven't synced", isPresented: $confirming) {
            Button("Sync first") { syncFirst() }
            Button("Sign out anyway", role: .destructive) { signOut() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If you sign out now, they are removed from this iPhone and can't be brought back.")
        }
    }

    private func signOut() {
        Task {
            do { try await Backend.shared.signOut() } catch { onError(error.localizedDescription) }
        }
    }

    private func syncFirst() {
        syncing = true
        DiarySync.shared.sendWaiting()
        Task {
            await app.refresh()
            for _ in 0..<50 where DiarySync.shared.isSending { try? await Task.sleep(for: .milliseconds(200)) }
            syncing = false
            if unsynced == 0 { signOut() } else { confirming = true }
        }
    }
}
