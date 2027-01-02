import NutraCore
import SwiftUI

/// Which foods gave the most of one nutrient, on a day or in the seven days up to it. A doctor passes the patient's
/// profile as `subject`.
struct NutrientDetailView: View {
    let nutrient: TrendNutrient
    let userId: UUID
    let subject: ProfileRow?
    var date = Date()

    private enum Span: Hashable { case day, week }

    @Environment(AppModel.self) private var app
    @AppStorage(MacroDisplay.netCarbsKey) private var netCarbs = false
    @State private var span = Span.day
    /// The seven days' foods; nil until they arrive.
    @State private var logs: [FoodLogRow]?
    @State private var error: String?

    private var net: Bool { netCarbs && nutrient == .carbs }
    private var title: String { net ? "Net carbs" : nutrient.title }
    private var dayName: String {
        Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    var body: some View {
        List {
            Section {
                Picker("Period", selection: $span) {
                    Text(dayName).tag(Span.day)
                    Text(Calendar.current.isDateInToday(date) ? "Last 7 days" : "7 days to then").tag(Span.week)
                }
                .pickerStyle(.segmented)
            }
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            if let logs {
                content(shown(logs))
            } else if error == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .toolTitle(title, subject: subject)
        .task(id: subject == nil ? app.logsVersion : 0) { await load() }
        .refreshable { await load() }
    }

    private func shown(_ logs: [FoodLogRow]) -> [FoodLogRow] {
        span == .week ? logs : logs.filter { Calendar.current.isDate($0.loggedAt, inSameDayAs: date) }
    }

    @ViewBuilder private func content(_ rows: [FoodLogRow]) -> some View {
        let result = NutrientSources(nutrient, netCarbs: net, in: rows.map { (name: $0.name, nutrients: $0.total) })
        Section {
            if rows.isEmpty {
                Text("No food logged.").foregroundStyle(.secondary)
            } else {
                ReportLine(name: span == .day ? "Total" : "Average a day", value: nutrient.format(headline(result, rows)), detail: targetText)
            }
        } footer: {
            if result.unlisted > 0 {
                Text("\(counted(result.unlisted, "food")) didn't list it, so the real amount is higher.")
            }
        }
        if !result.sources.isEmpty {
            Section("Where it came from") {
                ForEach(result.sources.prefix(20)) { source in
                    VStack(alignment: .leading, spacing: 4) {
                        ReportLine(name: source.name, value: nutrient.format(source.amount), detail: detail(source))
                        ProgressView(value: min(max(source.share, 0), 1)).tint(Theme.accent2).accessibilityHidden(true)
                    }
                }
            }
        } else if !rows.isEmpty {
            Section { Text("None of these foods list any.").foregroundStyle(.secondary) }
        }
    }

    /// Averages count the days with food, as on the Progress screens.
    private func headline(_ result: NutrientSources, _ rows: [FoodLogRow]) -> Double {
        span == .day ? result.total : result.total / Double(max(rows.loggedDays.count, 1))
    }

    private func detail(_ source: NutrientSources.Source) -> String {
        let share = source.share.formatted(.percent.precision(.fractionLength(0)))
        return source.times > 1 ? "\(share) of the total, logged \(source.times) times" : "\(share) of the total"
    }

    private var targetText: String? {
        guard let plan = (subject ?? app.profile)?.intakePlan, let target = plan.target(nutrient), !net else { return nil }
        switch plan.aim(nutrient) {
        case .limit: return "Limit \(nutrient.format(target)) a day"
        case .atLeast: return "Goal: at least \(nutrient.format(target)) a day"
        case .goal: return "Goal \(nutrient.format(target)) a day"
        case .none: return nil
        }
    }

    private func load() async {
        let day = Backend.dayInterval(date)
        let from = Calendar.current.date(byAdding: .day, value: -6, to: day.start) ?? day.start
        do {
            let rows = try await Backend.shared.foodLogs(userId: userId, from: from, to: day.end)
            try await Backend.shared.requireAccess(to: userId)
            if Task.isCancelled { return }
            logs = rows
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}
