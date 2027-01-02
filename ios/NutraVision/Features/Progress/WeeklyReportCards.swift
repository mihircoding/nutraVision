import NutraCore
import SwiftUI

struct WeeklyReportCards: View {
    let report: WeeklyReport
    let plan: IntakePlan
    let isThisWeek: Bool
    let forDoctor: Bool
    let unit: WeightUnit

    var body: some View {
        Text(loggedText).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        if report.intakeIsLow { CareNote(text: IntakePlan.lowIntakeNote(forDoctor: forDoctor)) }
        if report.hasEnoughFood {
            averages
            daysCard
            if report.best != nil || report.hardest != nil { highlights }
        }
        exercise
        weight
    }

    private var loggedText: String {
        if report.finishedDays == 0 { return "This week has just started. Each day counts once it's over." }
        var text = "Food logged on \(report.loggedDays) of \(counted(report.finishedDays, "day"))"
        text += isThisWeek ? " so far; today counts once it's over." : "."
        if !report.hasEnoughFood { text += " Averages need at least \(WeeklyReport.enoughDays) logged days." }
        return text
    }

    // MARK: Food

    private var averages: some View {
        ReportCard(title: "Daily averages") {
            ForEach(report.rows) { row in
                ReportLine(name: row.nutrient.title, value: row.nutrient.format(row.average), detail: change(row))
            }
            if report.rows.allSatisfy({ $0.previous == nil }) {
                Text("The week before has too few logged days to compare with.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func change(_ row: WeeklyReport.Row) -> String? {
        guard let change = row.change else { return nil }
        if abs(change) < 0.5 { return "Same as the week before" }
        return "\(row.nutrient.format(abs(change))) \(change > 0 ? "more" : "less") than the week before"
    }

    private var daysCard: some View {
        ReportCard(title: "Days on target") {
            ForEach(report.counts) { count in
                ReportLine(name: count.nutrient == .calories ? "Calories near the goal" : "\(count.nutrient.title) within the limit",
                           value: "\(count.met) of \(count.of)")
            }
            Text("Out of the days with food logged. Near the goal means within 10% of it, above or below."
                 + (plan.dayGoals?.varies == true ? " Each weekday is held to its own goal." : ""))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var highlights: some View {
        ReportCard(title: "What stood out") {
            if let best = report.best {
                ReportLine(name: "Went best", value: best.nutrient.title, detail: onTarget(best))
            }
            if let hardest = report.hardest {
                ReportLine(name: "Took the most work", value: hardest.nutrient.title, detail: onTarget(hardest))
            }
            if !forDoctor {
                Text("One week is only one week. Small steps add up.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func onTarget(_ count: WeeklyReport.DayCount) -> String {
        let what = plan.aim(count.nutrient) == .limit ? "Within the limit" : "Near the goal"
        return "\(what) on \(count.met) of \(counted(count.of, "day"))"
    }

    // MARK: Exercise and weight

    private var exercise: some View {
        ReportCard(title: "Exercise") {
            if report.exercise.workouts == 0 {
                Text("None logged this week.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ReportLine(name: counted(report.exercise.workouts, "workout"), value: "\(whole(report.exercise.minutes)) min",
                           detail: "About \(whole(report.exercise.kcal)) kcal")
            }
            Text("The week before: \(previousExercise)").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var previousExercise: String {
        let before = report.previousExercise
        return before.workouts == 0 ? "none logged" : "\(counted(before.workouts, "workout")), \(whole(before.minutes)) min"
    }

    private var weight: some View {
        ReportCard(title: "Weight") {
            if let kg = report.weightKg {
                ReportLine(name: "Average of the week", value: unit.format(kg: kg), detail: weightChange)
            } else {
                Text("No weigh-ins this week.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private var weightChange: String {
        guard let change = report.weightChangeKg else { return "No weigh-ins the week before to compare with" }
        if abs(change) < 0.05 { return "Same as the week before" }
        return "\(unit.format(kg: abs(change))) \(change > 0 ? "more" : "less") than the week before"
    }

    private func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
}
