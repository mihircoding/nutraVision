import Charts
import NutraCore
import SwiftUI

/// Every weigh-in as a dot, the smoothed trend as a line. Touch a day for its numbers.
struct WeightTrendChart: View {
    /// Oldest first.
    let weighIns: [WeighIn]
    let trend: WeightTrend
    let goalKg: Double?
    let unit: WeightUnit

    @State private var touched: Date?

    private var selected: WeightTrend.Point? {
        touched.flatMap { date in
            trend.points.min { abs($0.at.timeIntervalSince(date)) < abs($1.at.timeIntervalSince(date)) }
        }
    }

    private var domain: ClosedRange<Double> {
        var values = weighIns.map(\.kg) + trend.points.map(\.kg)
        if let goalKg { values.append(goalKg) }
        return unit.value(fromKg: (values.min() ?? 0) - 1)...unit.value(fromKg: (values.max() ?? 0) + 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            legend
            chart
        }
    }

    @ViewBuilder private var legend: some View {
        if let selected {
            Text("\(selected.at.formatted(.dateTime.month(.abbreviated).day())): trend \(unit.format(kg: selected.kg))")
                .font(.caption).foregroundStyle(.secondary)
        } else {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Circle().fill(Color.gray).frame(width: 7, height: 7)
                    Text("Weigh-ins")
                }
                HStack(spacing: 4) {
                    Capsule().fill(Theme.accent2).frame(width: 16, height: 3)
                    Text("Trend")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private var chart: some View {
        Chart {
            ForEach(Array(weighIns.enumerated()), id: \.offset) { _, weighIn in
                PointMark(x: .value("Date", weighIn.at), y: .value("Weight", unit.value(fromKg: weighIn.kg)))
                    .foregroundStyle(Color.gray)
                    .symbolSize(30)
            }
            ForEach(trend.points) { point in
                LineMark(x: .value("Date", point.at), y: .value("Weight", unit.value(fromKg: point.kg)))
                    .foregroundStyle(Theme.accent2)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let goalKg {
                RuleMark(y: .value("Goal", unit.value(fromKg: goalKg)))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text("Goal").font(.caption2).foregroundStyle(Color.secondary)
                    }
            }
            if let selected {
                RuleMark(x: .value("Date", selected.at)).foregroundStyle(Color.gray.opacity(0.4))
            }
        }
        .chartYScale(domain: domain)
        .chartXSelection(value: $touched)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 180)
        .accessibilityLabel("Weight and its trend, last 90 days")
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        guard let first = trend.points.first, let last = trend.points.last else { return "" }
        return "\(counted(weighIns.count, "weigh-in")). The trend went from \(unit.format(kg: first.kg)) to \(unit.format(kg: last.kg))"
    }
}
