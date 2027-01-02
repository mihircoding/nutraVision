import NutraCore
import SwiftUI

/// A quiet page of things done. Nothing here runs out or is lost, no doctor sees it, and it can be turned off.
struct MilestonesView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(MilestonesSetting.hiddenKey) private var hidden = false
    @State private var milestones: [Milestone]?
    @State private var error: String?

    private var reached: [Milestone] {
        (milestones ?? []).filter { $0.reachedOn != nil }.sorted { ($0.reachedOn ?? .distantPast) > ($1.reachedOn ?? .distantPast) }
    }

    var body: some View {
        List {
            if !hidden { content }
            Section {
                Toggle("Show milestones", isOn: Binding(get: { !hidden }, set: { hidden = !$0 })).tint(Theme.accent)
            } footer: {
                Text("Only you see this page. If you turn it off, you can turn it on again in Profile & Goals.")
            }
        }
        .navigationTitle("Milestones")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(hidden)|\(app.logsVersion)|\(app.vitalsVersion)") { if !hidden { await load() } }
        .refreshable { if !hidden { await load() } }
    }

    @ViewBuilder private var content: some View {
        if let error {
            Section { InlineError(message: error) { Task { await load() } } }
        }
        if milestones != nil {
            Section {
                if reached.isEmpty {
                    Text("Nothing here yet, and that's fine. Things you do in the app show up by themselves.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(reached) { done($0) }
            } header: {
                Text("Done")
            } footer: {
                Text("Once done, always done. A day without logging takes nothing away.")
            }
            let ahead = (milestones ?? []).filter { $0.reachedOn == nil }
            if !ahead.isEmpty {
                Section("If you like") { ForEach(ahead) { open($0) } }
            }
        } else if error == nil {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    private func done(_ milestone: Milestone) -> some View {
        row(milestone, icon: "checkmark.seal.fill", color: Theme.good,
            note: milestone.reachedOn.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "")
    }

    private func open(_ milestone: Milestone) -> some View {
        row(milestone, icon: "circle.dotted", color: .secondary, note: "\(milestone.count) of \(milestone.goal)")
    }

    private func row(_ milestone: Milestone, icon: String, color: Color, note: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(milestone.title)
                Text(milestone.detail).font(.footnote).foregroundStyle(.secondary)
                Text(note).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: icon).foregroundStyle(color).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        guard let profile = app.profile else { return }
        do {
            let fresh = try await Backend.shared.milestones(for: profile)
            if Task.isCancelled { return }
            milestones = fresh
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}
