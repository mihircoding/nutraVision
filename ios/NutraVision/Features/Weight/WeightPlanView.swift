import NutraCore
import SwiftUI

/// The smoothed weight, its real pace against the plan, and when the goal could be reached. What could push someone
/// toward losing weight when that isn't safe is left out: see `WeightPlanAnalysis`.
struct WeightPlanView: View {
    let userId: UUID
    let subject: ProfileRow?

    private struct Loaded {
        /// Oldest first.
        let weighIns: [WeighIn]
        let days: [LoggedDay]
    }

    @Environment(AppModel.self) private var app
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault
    @State private var loaded: Loaded?
    @State private var error: String?

    private static let chartDays = 90

    private var profile: ProfileRow? { subject ?? app.profile }

    private func analysis(_ data: Loaded, _ profile: ProfileRow) -> WeightPlanAnalysis {
        WeightPlanAnalysis(.init(weighIns: data.weighIns, goalKg: profile.goalWeightKg, plannedKgPerWeek: profile.plannedKgPerWeek,
                                 stats: profile.bodyStats, conditions: profile.conditions, days: data.days,
                                 plan: profile.intakePlan), now: Date())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let error {
                    InlineError(message: error) { Task { await load() } }
                }
                if let loaded, let profile {
                    WeightPlanCards(analysis: analysis(loaded, profile), weighIns: loaded.weighIns, goalKg: profile.goalWeightKg,
                                    plannedKgPerWeek: profile.plannedKgPerWeek, forDoctor: subject != nil, unit: unit)
                } else {
                    EmptyNote("", loaded: false, failed: error != nil).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .toolTitle("Weight plan", subject: subject)
        .task(id: subject == nil ? "\(app.weightsVersion)|\(app.logsVersion)" : "") { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        let now = Date()
        let window = DayWindow.last(Self.chartDays, before: now)
        let food = DayWindow.last(WeightTrend.paceDays, before: now)
        do {
            let weights = try await Backend.shared.weights(userId: userId, from: window.start, to: Backend.dayInterval(now).end)
            let logs = try await Backend.shared.foodLogs(userId: userId, from: food.start, to: food.end)
            try await Backend.shared.requireAccess(to: userId)
            if Task.isCancelled { return }
            loaded = Loaded(weighIns: weights.map(\.weighIn), days: logs.loggedDays)
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}

private struct WeightPlanCards: View {
    let analysis: WeightPlanAnalysis
    let weighIns: [WeighIn]
    let goalKg: Double?
    let plannedKgPerWeek: Double
    let forDoctor: Bool
    let unit: WeightUnit

    private func format(_ kg: Double) -> String { unit.format(kg: kg) }

    var body: some View {
        ForEach(Array(analysis.cautions.enumerated()), id: \.offset) { _, caution in
            CareNote(text: caution.text(forDoctor: forDoctor, format: format))
        }
        if let latest = analysis.trend.latest {
            ReportCard(title: "Trend weight") {
                Text(format(latest.kg)).font(.title2.weight(.semibold))
                Text("As of \(latest.at.formatted(.dateTime.month(.abbreviated).day()))")
                    .font(.caption).foregroundStyle(.secondary)
                WeightTrendChart(weighIns: weighIns, trend: analysis.trend, goalKg: analysis.showsPlan ? goalKg : nil, unit: unit)
            }
            pace
            if analysis.showsPlan { goal }
            if let energy = analysis.energy { EnergyCard(energy: energy) }
            if analysis.showsPlan, !forDoctor { CalorieCheckLink() }
            meaning
        } else {
            ContentUnavailableView("No weigh-ins in the last 90 days", systemImage: "scalemass",
                                   description: Text(forDoctor ? "The analysis appears once there are some."
                                       : "Log your weight now and then, and your trend shows up here."))
        }
    }

    // MARK: Cards

    private var pace: some View {
        ReportCard(title: "Pace") {
            if let pace = analysis.trend.pace {
                ReportLine(name: "Last 4 weeks", value: weekly(pace.kgPerWeek))
            } else {
                Text("Not enough weigh-ins yet to work out a pace.").font(.subheadline).foregroundStyle(.secondary)
            }
            if analysis.showsPlan { ReportLine(name: "Planned", value: weekly(plannedKgPerWeek)) }
        }
    }

    private func weekly(_ kg: Double) -> String {
        if abs(kg) < 0.05 { return "Steady" }
        return "\(kg < 0 ? "Down" : "Up") \(format(abs(kg))) a week"
    }

    private var goal: some View {
        ReportCard(title: "Goal") {
            if let goalKg { ReportLine(name: "Goal weight", value: format(goalKg)) }
            Text(projection).font(.subheadline)
        }
    }

    private var projection: String {
        switch analysis.projection {
        case .withheld: return ""
        case .noGoal: return "No goal weight is set."
        case .atGoal: return "The trend is at the goal weight."
        case .tooLittleData: return "There isn't enough data yet to say when the goal could be reached."
        case .level: return "The weight is close to level, so there's no date to give."
        case .wrongWay: return "The weight isn't moving toward the goal right now, so there's no date to give."
        case .tooFar: return "At this pace the goal is more than two years away, too far off to give a date."
        case .between(let early, let late):
            let style = Date.FormatStyle.dateTime.month(.wide).year()
            let first = early.formatted(style), last = late.formatted(style)
            let when = first == last ? "about \(first)" : "between about \(first) and \(last)"
            return "If the last 4 weeks carry on, the goal could be reached \(when). Few weights change that evenly, so take it as a rough guide."
        }
    }

    private var meaning: some View {
        ReportCard(title: "What this means") {
            ForEach(analysis.explanation(plannedKgPerWeek: plannedKgPerWeek, format: format), id: \.self) { Text($0).font(.subheadline) }
            Text("NutraVision is not medical advice. Talk to your doctor before changing your diet.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct CalorieCheckLink: View {
    var body: some View {
        NavigationLink { CalorieCheckView() } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check my calorie target").font(.subheadline.weight(.semibold))
                    Text("Does it fit what your diary and weight show?").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct EnergyCard: View {
    let energy: WeightPlanAnalysis.Energy

    var body: some View {
        ReportCard(title: "Estimated energy balance") {
            ReportLine(name: "Eaten", value: "\(about(energy.intakeKcal)) kcal a day",
                       detail: eaten)
            ReportLine(name: "Used", value: "\(about(energy.usedKcal)) kcal a day", detail: "Worked out from the food log and the weight trend")
            ReportLine(name: "Difference", value: difference)
            Text("A rough estimate. Food that wasn't logged, portion sizes and water weight can put it off by hundreds of calories. It isn't a reason to eat less.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var eaten: String {
        "Average of \(counted(energy.loggedDays, "logged day")) in the last 4 weeks"
            + (energy.leftOutDays == 0 ? "" : ", leaving out \(energy.leftOutDays) that \(energy.leftOutDays == 1 ? "looks" : "look") half logged")
    }

    private var difference: String {
        let size = (abs(energy.balanceKcal) / 50).rounded() * 50
        if size < 50 { return "About even" }
        return "\(about(size)) kcal \(energy.balanceKcal < 0 ? "under" : "over") a day"
    }

    /// To the nearest 50: more digits would promise more than the estimate can keep.
    private func about(_ kcal: Double) -> String {
        "About " + ((kcal / 50).rounded() * 50).formatted(.number.precision(.fractionLength(0)))
    }
}
