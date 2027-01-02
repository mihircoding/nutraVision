import NutraCore
import SwiftUI

/// What the server doesn't have yet, and what it refused, with a way to fix or discard it. Use as a link's destination
/// or in a sheet's NavigationStack.
struct SyncStatusView: View {
    @Environment(AppModel.self) private var app
    @State private var fixing: PendingChange?
    @State private var discarding: PendingChange?
    @State private var trying = false
    @State private var error: String?
    private var sync: DiarySync { .shared }

    var body: some View {
        List {
            if !sync.failed.isEmpty {
                Section {
                    ForEach(sync.failed) { failedRow($0) }
                } header: {
                    Text("Couldn't be saved")
                } footer: {
                    Text("These are only on this iPhone. Your care team can't see them.")
                }
            }
            Section {
                if sync.waiting.isEmpty {
                    Label("Nothing is waiting to sync", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                }
                ForEach(sync.waiting) { Label(title($0), systemImage: symbol($0)) }
            } header: {
                Text("Waiting to sync")
            } footer: {
                if !sync.waiting.isEmpty {
                    Text("These are saved on this iPhone and are sent by themselves, in this order, once there's a connection. Signing out removes them.")
                }
            }
            Section {
                Button { tryNow() } label: {
                    HStack {
                        Text("Try now")
                        if trying || sync.isSending { Spacer(); ProgressView() }
                    }
                }
                .disabled(trying)
                if !sync.isConnected, !trying {
                    Label("No connection right now", systemImage: "wifi.slash").font(.footnote).foregroundStyle(.secondary)
                }
                if let problem = error ?? sync.problem { Text(problem).font(.footnote).foregroundStyle(Theme.bad) }
            }
        }
        .navigationTitle("Sync")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $fixing) { FixEntryView(change: $0) }
        .confirmationDialog("Discard this change?", isPresented: Binding { discarding != nil } set: { if !$0 { discarding = nil } },
                            titleVisibility: .visible, presenting: discarding) { change in
            Button("Discard", role: .destructive) { discard(change) }
        } message: { change in
            Text(change.action == .insert ? "\(change.title) is removed from your diary." : "Your diary goes back to what was saved before.")
        }
    }

    private func failedRow(_ change: PendingChange) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title(change), systemImage: symbol(change))
            Text(change.failure ?? "").font(.footnote).foregroundStyle(Theme.bad)
            HStack {
                if change.action != .delete { Button("Fix") { fixing = change } }
                Button("Try again") { sync.tryAgain(change) }
                Button("Discard", role: .destructive) { discarding = change }
            }
            .buttonStyle(.bordered).controlSize(.small)
        }
        .padding(.vertical, 2)
    }

    private func title(_ change: PendingChange) -> String {
        switch change.action {
        case .insert: return change.title
        case .update: return "Change to \(change.title)"
        case .delete: return "Delete \(change.title)"
        }
    }

    private func symbol(_ change: PendingChange) -> String {
        switch change.table {
        case .food: return "fork.knife"
        case .fluids: return "drop"
        case .weights: return "scalemass"
        case .workouts: return "figure.run"
        case .vitals: return "heart.text.square"
        case .symptoms: return "list.bullet.clipboard"
        }
    }

    private func tryNow() {
        trying = true
        DiarySync.shared.sendWaiting()
        Task {
            await app.refresh()
            trying = false
        }
    }

    private func discard(_ change: PendingChange) {
        do {
            try sync.discard(change)
            error = nil
        } catch {
            self.error = error.localizedDescription
            return
        }
        Task {
            if change.table == .food, change.action == .insert { await HealthSync.shared.remove(change.rowId) }
            if change.table == .vitals, change.action == .insert { await HealthReadings.shared.remove(change.rowId) }
            app.weightsVersion += 1
            app.vitalsVersion += 1
            app.symptomsVersion += 1
            try? await app.reloadToday()
        }
    }
}
