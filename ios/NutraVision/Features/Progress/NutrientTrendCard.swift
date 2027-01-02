import Charts
import NutraCore
import SwiftUI

/// One nutrient: its average, how that compares, and a bar per day (per week over 90 days). Touch a bar for its number.
struct NutrientTrendCard: View {
    let nutrient: TrendNutrient
    let plan: IntakePlan
    let window: DayWindow
    private let trend: NutrientTrend
    private let points: [TrendPoint]
    private let target: Double?

    @State private var touched: Date?

    init(nutrient: TrendNutrient, plan: IntakePlan, days: [LoggedDay], window: DayWindow) {
        self.nutrient = nutrient
        self.plan = plan
        self.window = window
        trend = NutrientTrend(nutrient, days: days, window: window)
        points = TrendPoint.series(nutrient, days: days, window: window)
        target = plan.target(nutrient)
    }

    private var selected: TrendPoint? {
        touched.flatMap { date in points.first { $0.start <= date && date < $0.end } }
    }

    var body: some View {
        ReportCard(title: nutrient.title) {
            if let average = trend.average {
                headline(average)
                chart
                ForEach(notes, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
            } else {
                Text("None of the foods logged list it.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func headline(_ average: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let selected {
                Text(nutrient.format(selected.value)).font(.title3.weight(.semibold))
                Text(period(of: selected)).font(.caption).foregroundStyle(.secondary)
            } else {
                Text("\(nutrient.format(average)) a day on average").font(.title3.weight(.semibold))
                Text(targetText ?? "No set target").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var targetText: String? {
        guard let target else { return nil }
        switch plan.aim(nutrient) {
        case .goal: return "Goal \(nutrient.format(target))"
        case .atLeast: return "Goal: at least \(nutrient.format(target))"
        case .limit: return "Limit \(nutrient.format(target))"
        case .none: return nil
        }
    }

    private func period(of point: TrendPoint) -> String {
        let first = point.start.formatted(.dateTime.month(.abbreviated).day())
        guard window.days > 31 else { return first }
        return "Average of \(counted(point.loggedDays, "logged day")) in the week from \(first)"
    }

    private var notes: [String] {
        var out: [String] = []
        if let change = trend.change {
            let size = abs(change)
            let word = change > 0 ? "more" : "less"
            out.append(size < 0.5 ? "The same as the \(window.days) days before."
                : "\(nutrient.format(size)) \(word) a day than in the \(window.days) days before.")
        } else {
            out.append("Not enough days logged to compare with the \(window.days) days before.")
        }
        if nutrient == .calories, plan.dayGoals?.varies == true {
            out.append("The goal differs by weekday; the line is the week's average.")
        }
        if trend.unlistedFoods > 0 {
            out.append("\(counted(trend.unlistedFoods, "food")) didn't list it, so the real amount is higher.")
        }
        return out
    }

    // MARK: Chart

    private var top: Double { max(points.map(\.value).max() ?? 0, target ?? 0, 1) * 1.2 }
    private var barWidth: CGFloat { window.days <= 7 ? 22 : window.days > 31 ? 14 : 6 }

    private var chart: some View {
        Chart {
            ForEach(points) { point in
                BarMark(x: .value("Day", point.middle), y: .value(nutrient.title, point.value), width: .fixed(barWidth))
                    .foregroundStyle(Theme.accent2)
                    .opacity(selected == nil || selected == point ? 1 : 0.4)
                    .cornerRadius(3)
            }
            if let target {
                RuleMark(y: .value("Target", target))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text(plan.aim(nutrient) == .limit ? "Limit" : "Goal").font(.caption2).foregroundStyle(Color.secondary)
                    }
            }
        }
        .chartXScale(domain: window.start...window.end)
        .chartYScale(domain: 0...top)
        .chartXSelection(value: $touched)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 150)
        .accessibilityLabel("\(nutrient.title), last \(window.days) days")
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        var parts = ["Average \(nutrient.format(trend.average ?? 0)) over \(counted(trend.loggedDays, "logged day"))"]
        if let targetText { parts.append(targetText) }
        if let low = points.map(\.value).min(), let high = points.map(\.value).max() {
            parts.append("From \(nutrient.format(low)) to \(nutrient.format(high))")
        }
        return parts.joined(separator: ". ")
    }
}
