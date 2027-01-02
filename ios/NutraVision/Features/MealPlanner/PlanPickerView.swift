import NutraCore
import SwiftUI

/// Chooses what to plan for one meal: something typed in, or a recipe.
struct PlanPickerView: View {
    let day: Date
    let meal: Meal

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var onlyMine = true
    @State private var name = ""
    @State private var kcal = ""

    private var conditionIds: [String] { ConditionCatalog.normalized(app.profile?.conditions ?? []) }

    /// Recipes for this meal first.
    private var recipes: [HomeRecipe] {
        let found = RecipeLibrary.search(search, in: onlyMine ? RecipeLibrary.recipes(forAll: conditionIds) : RecipeLibrary.all)
        return found.filter { $0.meal == meal } + found.filter { $0.meal != meal }
    }

    private var mine: [SavedMealRow] {
        (FoodLibrary.shared.meals ?? []).filter { search.isEmpty || $0.verdictName.localizedCaseInsensitiveContains(search) }
    }

    private var typed: PlannableDish? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, NumberInput.isValidOptional(kcal, in: NumberInput.kcal) else { return nil }
        return PlannableDish(name: trimmed, perServing: TypedDishFields.nutrients(kcal))
    }

    var body: some View {
        NavigationStack {
            List {
                if search.isEmpty {
                    Section("Anything else") {
                        TypedDishFields(name: $name, kcal: $kcal)
                        NavigationLink("Next") { if let typed { form(typed) } }.disabled(typed == nil)
                    }
                }
                if !mine.isEmpty {
                    Section("My meals & recipes") {
                        ForEach(mine) { saved in
                            NavigationLink { form(PlannableDish(saved)) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(saved.name)
                                    Text("\(Int(saved.perServing.kcal.rounded())) kcal").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
                Section("Recipes") {
                    if conditionIds != ["general"] { Toggle("Only for my conditions", isOn: $onlyMine) }
                    if recipes.isEmpty { Text("No recipes match.").foregroundStyle(.secondary) }
                    ForEach(recipes) { recipe in
                        NavigationLink { form(PlannableDish(recipe)) } label: { row(recipe) }
                    }
                }
            }
            .searchable(text: $search, prompt: "Recipe or ingredient")
            .navigationTitle("\(meal == .snack ? "Snack" : meal.title), \(day.formatted(.dateTime.weekday(.wide)))")
            .navigationBarTitleDisplayMode(.inline)
            .task { try? await FoodLibrary.shared.loadMeals() }  // without them the recipes still work
            .keyboardDoneButton()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func form(_ dish: PlannableDish) -> some View {
        AddToPlanForm(dish: dish, day: day, meal: meal) { dismiss() }
    }

    private func row(_ recipe: HomeRecipe) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(recipe.title)
            Text("\(recipe.meal.title) · \(recipe.minutes) min · \(Int(recipe.perServing.kcal.rounded())) kcal")
                .font(.caption).foregroundStyle(.secondary)
            AvoidedFoodsNote(recipe: recipe)
        }
    }
}
