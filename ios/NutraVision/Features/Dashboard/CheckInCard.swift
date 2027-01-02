import NutraCore
import SwiftUI

/// One useful sentence about today, and recipes that go with it. Worked out on the phone: nothing is sent anywhere.
struct CheckInCard: View {
    let profile: ProfileRow
    let day: DayModel?
    /// The logged days of the last week, without today; nil until they arrive.
    let week: [LoggedDay]?

    var body: some View {
        DashboardBox {
            Label("Daily check-in", systemImage: "lightbulb").font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent2)
                .accessibilityAddTraits(.isHeader)
            if let day, day.loaded, let week {
                content(checkIn(day, week))
            } else {
                Text("Loading…").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func checkIn(_ day: DayModel, _ week: [LoggedDay]) -> DailyCheckIn {
        DailyCheckIn(.init(foods: day.logs.map { .init(meal: $0.meal, nutrients: $0.total) }, plan: profile.intakePlan,
                           goalKcal: AppModel.goalKcal(profile: profile, day: day), mealSplit: profile.goalSettings.mealSplit,
                           week: week, now: Date()))
    }

    @ViewBuilder private func content(_ checkIn: DailyCheckIn) -> some View {
        Text(checkIn.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("check-in-text")
        if let note = checkIn.note { Text(note).font(.caption).foregroundStyle(.secondary) }
        if !checkIn.recipes.isEmpty, let meal = checkIn.meal {
            Text("Ideas for \(meal.title.lowercased())").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(checkIn.recipes) { recipe in
                NavigationLink { RecipeDetailView(recipe: recipe) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: meal.recipeIcon).foregroundStyle(Theme.accent).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recipe.title).font(.subheadline)
                            Text(facts(recipe, checkIn.nutrient)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func facts(_ recipe: HomeRecipe, _ nutrient: TrendNutrient?) -> String {
        let shown = nutrient ?? .calories
        let amount = shown.value(in: recipe.perServing).map(shown.format)
        let what = shown == .calories ? "" : " \(shown.title.lowercased())"
        return ["\(recipe.minutes) min", amount.map { $0 + what }].compactMap { $0 }.joined(separator: " · ")
    }
}
