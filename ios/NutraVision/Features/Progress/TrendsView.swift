import NutraCore
import SwiftUI

/// Averages and charts of the last 7, 30 or 90 full days, each against its goal or limit and the period before.
struct TrendsView: View {
    let userId: UUID
    let subject: ProfileRow?

    private enum Span: Int, CaseIterable { case week = 7, month = 30, quarter = 90 }
    private struct Loaded {
        let window: DayWindow
        /// The window's logged days and those of the period before it.
        let days: [LoggedDay]
    }

    @Environment(AppModel.self) private var app
    @State private var span = Span.month
    @State private var loaded: Loaded?
    @State private var error: String?

    private var profile: ProfileRow? { subject ?? app.profile }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                Picker("Period", selection: $span) {
                    ForEach(Span.allCases, id: \.self) { Text("\($0.rawValue) days").tag($0) }
                }
                .pickerStyle(.segmented)
                if let error {
                    InlineError(message: error) { Task { await load() } }
                }
                // Until the chosen period has arrived, the old one under the new label would be wrong.
                if let loaded, loaded.window.days == span.rawValue, let profile {
                    content(loaded, plan: profile.intakePlan)
                } else {
                    EmptyNote("", loaded: false, failed: error != nil).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .toolTitle("Trends", subject: subject)
        .task(id: "\(span.rawValue)|\(subject == nil ? app.logsVersion : 0)") { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder private func content(_ loaded: Loaded, plan: IntakePlan) -> some View {
        let current = loaded.days.filter { loaded.window.contains($0.day) }
        Text(summary(logged: current.count))
            .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        if !current.isEmpty {
            if plan.isLow(current) { CareNote(text: IntakePlan.lowIntakeNote(forDoctor: subject != nil)) }
            if let split = MacroSplit(days: current) {
                MacroSplitCard(split: split, target: MacroSplit(plan.targets))
            }
            ForEach(plan.nutrients) { nutrient in
                NutrientTrendCard(nutrient: nutrient, plan: plan, days: loaded.days, window: loaded.window)
                    .id("\(nutrient.id)|\(span.rawValue)")  // drops the selected bar of another period
            }
        }
    }

    private func summary(logged: Int) -> String {
        if logged == 0 { return "No food logged in the last \(span.rawValue) days. Today counts once it's over." }
        return "Food logged on \(logged) of the last \(span.rawValue) days. Averages are over those days only; today counts once it's over."
    }

    private func load() async {
        let days = span.rawValue
        let window = DayWindow.last(days, before: Date())
        do {
            let logs = try await Backend.shared.foodLogs(userId: userId, from: window.previous().start, to: window.end)
            try await Backend.shared.requireAccess(to: userId)
            guard !Task.isCancelled, days == span.rawValue else { return }
            loaded = Loaded(window: window, days: logs.loggedDays)
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}
