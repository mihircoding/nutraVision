import NutraCore
import SwiftUI

/// Today's nutrients against their goals and limits. Each opens the foods it came from.
struct NutrientsCard: View {
    let profile: ProfileRow
    let day: DayModel?

    @AppStorage(MacroDisplay.percentKey) private var inPercent = false
    @AppStorage(MacroDisplay.netCarbsKey) private var netCarbs = false

    private var loaded: Bool { day?.loaded == true }

    var body: some View {
        let plan = profile.intakePlan
        DashboardBox {
            ForEach(Self.shown(plan)) { nutrient in
                NavigationLink {
                    NutrientDetailView(nutrient: nutrient, userId: profile.id, subject: nil)
                } label: {
                    row(nutrient, plan)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows which foods it came from")
            }
        }
    }

    /// Calories are the ring's.
    private static func shown(_ plan: IntakePlan) -> [TrendNutrient] {
        [.protein, .carbs, .fat, .satFat, .sodium, .fiber] + plan.nutrients.filter { $0.mineral != nil }
    }

    private func row(_ nutrient: TrendNutrient, _ plan: IntakePlan) -> some View {
        let foods = day?.logs.map(\.total) ?? []
        let eaten = foods.sum()
        let net = nutrient == .carbs && netCarbs
        let value = net ? eaten.netCarbsG : nutrient.value(in: eaten) ?? 0
        let target = net ? max(plan.targets.carbsG - plan.targets.fiberG, 0) : plan.target(nutrient) ?? 0
        let over = nutrient != .protein && plan.aim(nutrient) == .limit && value > target
        let unlisted = loaded && nutrient.mineral != nil ? nutrient.mineral.flatMap { MineralIntake($0, in: foods).note } : nil
        return NutrientRow(title: net ? "Net carbs" : nutrient.title, value: text(nutrient, value, target, eaten, plan, net: net),
                           fraction: target > 0 ? value / target : 0, over: loaded && over, note: unlisted)
    }

    private func text(_ nutrient: TrendNutrient, _ value: Double, _ target: Double, _ eaten: Nutrients, _ plan: IntakePlan,
                      net: Bool) -> String {
        guard loaded else { return "– of \(nutrient.format(target))" }
        if inPercent, !net, let macro = Macro(rawValue: nutrient.rawValue) {
            let goal = "goal \(Int(plan.targets.percent(macro).rounded()))% of calories"
            guard let split = MacroSplit(proteinG: eaten.proteinG, carbsG: eaten.carbsG, fatG: eaten.fatG) else { return goal }
            let share = macro == .protein ? split.protein : macro == .carbs ? split.carbs : split.fat
            return "\(Int((share * 100).rounded()))%, \(goal)"
        }
        return "\(Int(value.rounded()).formatted()) of \(nutrient.format(target))"
    }
}

private struct NutrientRow: View {
    let title: String
    let value: String
    let fraction: Double
    let over: Bool
    /// Why the value may be too low.
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                    Spacer(minLength: 12)
                    amount
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    amount
                }
            }
            .font(.subheadline)
            ProgressView(value: min(max(fraction, 0), 1)).tint(over ? Theme.bad : Theme.accent).accessibilityHidden(true)
            if let note { Text(note).font(.caption).foregroundStyle(Theme.moderation) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var amount: some View {
        HStack(spacing: 4) {
            if over { Image(systemName: "exclamationmark.triangle.fill").font(.caption).accessibilityLabel("Over the limit") }
            Text(value).monospacedDigit()
        }
        .foregroundStyle(over ? Theme.bad : Color.secondary)
    }
}
