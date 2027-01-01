import NutraCore
import SwiftUI

/// One week of food, exercise and weight next to the week before. Earlier weeks are a tap away.
struct WeeklyReportView: View {
    let userId: UUID
    let subject: ProfileRow?

    private struct Loaded {
        let week: DayWindow
        let days: [LoggedDay]
        let workouts: [WeeklyReport.Workout]
        let weighIns: [WeighIn]
    }

    @Environment(AppModel.self) private var app
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault
    /// Any date in the week on screen.
    @State private var anchor = Date()
    @State private var loaded: Loaded?
    @State private var error: String?

    private var profile: ProfileRow? { subject ?? app.profile }
    private var week: DayWindow { .week(of: anchor) }
    private var isThisWeek: Bool { week.contains(Date()) }

    private func report(_ data: Loaded, _ profile: ProfileRow) -> WeeklyReport {
        WeeklyReport(week: data.week, days: data.days, workouts: data.workouts, weighIns: data.weighIns,
                     plan: profile.intakePlan, addsExercise: profile.addExerciseKcal, now: Date())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                stepper
                if let error {
                    InlineError(message: error) { Task { await load() } }
                }
                if let loaded, loaded.week == week, let profile {
                    WeeklyReportCards(report: report(loaded, profile), plan: profile.intakePlan, isThisWeek: isThisWeek,
                                      forDoctor: subject != nil, unit: unit)
                } else {
                    EmptyNote("", loaded: false, failed: error != nil).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .toolTitle("Weekly report", subject: subject)
        .task(id: "\(week.start.timeIntervalSince1970)|\(subject == nil ? app.logsVersion + app.weightsVersion : 0)") { await load() }
        .refreshable { await load() }
    }

    private var stepper: some View {
        HStack {
            Button { step(-1) } label: { Image(systemName: "chevron.left").padding(8) }
                .accessibilityLabel("Previous week")
            Spacer()
            VStack(spacing: 2) {
                Text(title).font(.headline)
                if isThisWeek { Text("This week").font(.caption).foregroundStyle(.secondary) }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button { step(1) } label: { Image(systemName: "chevron.right").padding(8) }
                .accessibilityLabel("Next week")
                .disabled(isThisWeek)
        }
        .buttonStyle(.borderless)
    }

    private var title: String {
        let last = Calendar.current.date(byAdding: .day, value: -1, to: week.end) ?? week.end
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        return "\(week.start.formatted(style)) – \(last.formatted(style.year()))"
    }

    private func step(_ n: Int) {
        error = nil
        anchor = Calendar.current.date(byAdding: .weekOfYear, value: n, to: week.start) ?? anchor
    }

    private func load() async {
        let week = self.week
        let from = week.previous().start
        do {
            let logs = try await Backend.shared.foodLogs(userId: userId, from: from, to: week.end)
            let workouts = try await Backend.shared.workouts(userId: userId, from: from, to: week.end)
            let weights = try await Backend.shared.weights(userId: userId, from: from, to: week.end)
            try await Backend.shared.requireAccess(to: userId)
            guard !Task.isCancelled, week == self.week else { return }  // moved to another week meanwhile
            loaded = Loaded(week: week, days: logs.loggedDays,
                            workouts: workouts.map { .init(at: $0.startedAt, minutes: $0.durationMin, kcal: $0.kcal) },
                            weighIns: weights.map(\.weighIn))
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}
