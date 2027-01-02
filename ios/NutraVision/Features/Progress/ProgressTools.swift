import NutraCore
import SwiftUI

extension ProfileRow {
    var intakePlan: IntakePlan {
        var plan = IntakePlan(targets: targets, mineralLimits: mineralLimits, conditions: conditions, sex: sex,
                              doctorKcal: targetsSource == .doctor ? targets.kcal : nil)
        plan.dayGoals = dayGoals
        return plan
    }

    /// The pace the calorie target works toward; an automatic one can be held back for safety.
    var plannedKgPerWeek: Double {
        guard targetsSource == .auto else { return weeklyRateKg }
        return TargetCalculator.realWeeklyRateKg(stats: bodyStats, conditionIds: conditions, weeklyRateKg: weeklyRateKg)
    }
}

extension Array where Element == FoodLogRow {
    var loggedDays: [LoggedDay] { LoggedDay.group(map { (at: $0.loggedAt, nutrients: $0.total) }) }
}

/// The way from Progress to its analysis screens.
struct ProgressTools: View {
    let userId: UUID
    let subject: ProfileRow?

    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(MilestonesSetting.hiddenKey) private var hidesMilestones = false

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 10) {
            NavigationLink { TrendsView(userId: userId, subject: subject) } label: {
                tile("Trends", "Averages and charts", "chart.bar.xaxis")
            }
            NavigationLink { WeeklyReportView(userId: userId, subject: subject) } label: {
                tile("Weekly report", "This week and last", "calendar")
            }
            // For the person only, like the milestones: both speak to them, not about them.
            if subject == nil {
                NavigationLink { MonthlyReviewView() } label: { tile("Monthly review", "Last month in plain words", "calendar.badge.checkmark") }
            }
            NavigationLink { WeightPlanView(userId: userId, subject: subject) } label: {
                tile("Weight plan", "Trend, pace and goal", "scalemass")
            }
            NavigationLink { HistoryView(userId: userId, subject: subject) } label: {
                tile("Timeline", "Everything, day by day", "list.bullet.below.rectangle")
            }
            if subject == nil, !hidesMilestones {
                NavigationLink { MilestonesView() } label: { tile("Milestones", "Things you've done", "checkmark.seal") }
            }
        }
        .buttonStyle(.plain)
    }

    private func tile(_ title: String, _ detail: String, _ icon: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon).foregroundStyle(Theme.accent2).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.leading)
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A titled box on the analysis screens.
struct ReportCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

/// A name and its value; the value moves below the name when the text is large.
struct ReportLine: View {
    let name: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name)
                    Spacer(minLength: 12)
                    Text(value).fontWeight(.semibold).monospacedDigit()
                }
                VStack(alignment: .leading) {
                    Text(name)
                    Text(value).fontWeight(.semibold).monospacedDigit()
                }
            }
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Something to talk to a doctor about. An icon and words, never color alone.
struct CareNote: View {
    let text: String

    var body: some View {
        Label {
            Text(text).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: "stethoscope").foregroundStyle(Theme.moderation)
        }
        .font(.subheadline)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.moderation.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

private struct ToolTitle: ViewModifier {
    let title: String
    let subject: ProfileRow?

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // A doctor always sees whose records these are.
                if let subject {
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 0) {
                            Text(title).font(.headline).lineLimit(1)
                            Text([subject.displayName, subject.birthDateText.map { "Born \($0)" }].compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                    }
                }
            }
    }
}

extension View {
    func toolTitle(_ title: String, subject: ProfileRow?) -> some View { modifier(ToolTitle(title: title, subject: subject)) }
}

/// "3 days", "1 day".
func counted(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }
