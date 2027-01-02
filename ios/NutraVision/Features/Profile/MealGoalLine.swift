import NutraCore
import SwiftUI

/// What a meal has so far against its part of the day: "320 of 480 kcal · 30 of 45 g carbs".
struct MealGoalLine: View {
    let eaten: Nutrients
    let goal: MealGoal
    /// Show "–" while the day is still loading.
    var loaded = true
    /// A food without its carbs listed: the number must not pass for the whole meal's.
    var carbsIncomplete = false

    var body: some View {
        Text(text).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            .accessibilityLabel(text.replacingOccurrences(of: " · ", with: ", "))
    }

    private var text: String {
        guard loaded else { return "–" }
        let carbs = carbsIncomplete ? "carbs incomplete" : "\(whole(eaten.carbsG)) of \(whole(goal.carbsG)) g carbs"
        return "\(whole(eaten.kcal)) of \(whole(goal.kcal)) kcal · \(carbs)"
    }

    private func whole(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
}

/// Every meal of a day against its goal.
struct MealGoalLines: View {
    let day: DayModel?
    let profile: ProfileRow
    let split: MealSplit

    var body: some View {
        let dayKcal = AppModel.goalKcal(profile: profile, day: day)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Meal.allCases, id: \.self) { meal in
                let foods = day?.logs.filter { $0.meal == meal }.map(\.total) ?? []
                VStack(alignment: .leading, spacing: 2) {
                    Text(meal.title).font(.subheadline)
                    MealGoalLine(eaten: foods.sum(), goal: split.goal(for: meal, dayKcal: dayKcal, dayCarbsG: profile.targets.carbsG),
                                 loaded: day?.loaded == true, carbsIncomplete: foods.contains(where: \.carbsLookMissing))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
