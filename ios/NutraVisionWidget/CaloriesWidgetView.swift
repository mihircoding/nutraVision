import NutraCore
import SwiftUI
import WidgetKit

struct CaloriesWidgetView: View {
    let content: WidgetContent
    @Environment(\.widgetFamily) private var family
    /// Has `.privacy` when the phone is locked and its owner hides widget data: VoiceOver must keep the numbers back too.
    @Environment(\.redactionReasons) private var redactions

    private var spoken: String { redactions.contains(.privacy) ? "Calories today, hidden while locked" : content.spoken }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text(content.inline).privacySensitive()
        case .systemMedium: medium
        default: small
        }
    }

    // MARK: Home Screen

    private var small: some View {
        Group {
            if let message = content.message {
                MessageView(text: message)
            } else {
                VStack(spacing: 6) {
                    CalorieRing(content: content)
                    if content.isNewDay {
                        Text("Open to update").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var medium: some View {
        VStack(spacing: 10) {
            if let message = content.message {
                MessageView(text: message).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 16) {
                    CalorieRing(content: content)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken)
                    details.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: .infinity)
            }
            if content.canAdd { AddLinks() }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder private var details: some View {
        if case .today(_, let lines) = content {
            ViewThatFits(in: .vertical) {
                NutrientLines(lines: lines, bars: true)
                NutrientLines(lines: lines, bars: false)
                NutrientLines(lines: Array(lines.prefix(2)), bars: false)
            }
        } else {
            Text("A new day. Open NutraVision to update.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    // MARK: Lock Screen: calories only, as the nutrients could give away a condition

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if content.message != nil {
                Image(systemName: "fork.knife")
            } else {
                Gauge(value: content.fraction) {
                    EmptyView()
                } currentValueLabel: {
                    VStack(spacing: 0) {
                        Text(content.number).font(.system(.body, design: .rounded).weight(.semibold))
                        Text(content.shortCaption).font(.caption2)
                    }
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .privacySensitive()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let message = content.message {
                Label("NutraVision", systemImage: "fork.knife").font(.headline)
                Text(message).font(.caption)
            } else {
                Text(content.inline).font(.headline).minimumScaleFactor(0.7).lineLimit(1).privacySensitive()
                Gauge(value: content.fraction) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                    .privacySensitive()
                Text(content.isNewDay ? "Open to update" : "Today").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// What the views show of each state that has numbers.
private extension WidgetContent {
    var isNewDay: Bool { if case .newDay = self { return true } else { return false } }

    var number: String {
        switch self {
        case .today(let calories, _): return calories.amount
        case .newDay(let goal): return goal.formatted(.number.precision(.fractionLength(0)))
        default: return "–"
        }
    }

    var caption: String { if case .today(let calories, _) = self { return calories.caption } else { return "kcal goal" } }
    var shortCaption: String { if case .today(let calories, _) = self { return calories.isOver ? "over" : "left" } else { return "goal" } }
    var fraction: Double { if case .today(let calories, _) = self { return calories.fraction } else { return 0 } }
    var isOver: Bool { if case .today(let calories, _) = self { return calories.isOver } else { return false } }
    var inline: String { message == nil ? "\(number) \(caption)" : "Open NutraVision" }

    var spoken: String {
        if let message { return message }
        if case .today(let calories, _) = self { return calories.spoken }
        return "Today's goal is \(number) kcal. Open NutraVision to update."
    }
}

private struct MessageView: View {
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "fork.knife").font(.title3).foregroundStyle(Theme.accent).accessibilityHidden(true)
            Text(text).font(.footnote).multilineTextAlignment(.center)
        }
    }
}

private struct CalorieRing: View {
    let content: WidgetContent

    var body: some View {
        ZStack {
            Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 9)
            Circle().trim(from: 0, to: content.fraction)
                .stroke(content.isOver ? Theme.bad : Theme.accent, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
                .privacySensitive()
            VStack(spacing: 0) {
                Text(content.number).font(.title2.bold().monospacedDigit()).privacySensitive()
                Text(content.caption).font(.caption2).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(14)
        }
        .padding(5)  // half of the stroke lies outside the circle
        .aspectRatio(1, contentMode: .fit)
    }
}

private struct NutrientLines: View {
    let lines: [WidgetSnapshot.Line]
    let bars: Bool
    @Environment(\.redactionReasons) private var redactions

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(line.nutrient.title).foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Text(line.amount).monospacedDigit().foregroundStyle(line.isOver ? Theme.bad : Color.primary)
                            .privacySensitive()
                    }
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    if bars {
                        ProgressView(value: line.fraction).tint(line.isOver ? Theme.bad : Theme.accent).privacySensitive()
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(redactions.contains(.privacy) ? "\(line.nutrient.title), hidden while locked" : line.spoken)
            }
        }
    }
}

private struct AddLinks: View {
    var body: some View {
        HStack(spacing: 8) {
            link(.food, "Add food", "plus")
            link(.barcode, "Barcode", "barcode.viewfinder")
            link(.photo, "Photo", "camera")
        }
    }

    private func link(_ screen: AddLink, _ title: String, _ icon: String) -> some View {
        Link(destination: screen.url) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text(title)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Theme.accent2)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(Theme.accent2.opacity(0.15), in: Capsule())
        }
        .accessibilityLabel(title == "Photo" ? "Photo scan" : title)
    }
}
