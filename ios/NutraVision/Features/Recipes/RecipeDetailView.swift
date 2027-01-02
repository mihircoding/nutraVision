import NutraCore
import SwiftUI

struct RecipeDetailView: View {
    let recipe: HomeRecipe

    @Environment(AppModel.self) private var app
    @State private var cooking: Int
    @State private var portion = 1.0
    @State private var meal: Meal
    @State private var saving = false
    @State private var error: String?
    @State private var addedTo: Meal?
    @State private var planning = false

    init(recipe: HomeRecipe) {
        self.recipe = recipe
        _cooking = State(initialValue: recipe.servings)
        _meal = State(initialValue: recipe.meal)
    }

    private var myConditions: [String] { app.profile?.conditions ?? [] }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(recipe.title).font(.title2.bold())
                    Text(recipe.summary).foregroundStyle(.secondary)
                    Label("\(recipe.minutes) min · \(recipe.meal.title)", systemImage: recipe.meal.recipeIcon)
                        .font(.subheadline).foregroundStyle(Theme.accent2)
                    Text(recipe.allergenText).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section("Fit for you") { VerdictBadge(verdict: app.verdict(for: recipe, portion: portion)) }
            ingredients
            Section("Steps") {
                ForEach(recipe.steps.indices, id: \.self) { i in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.headline).foregroundStyle(Theme.accent)
                        Text(recipe.steps[i])
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            RecipeTipsSection(recipe: recipe, conditionIds: myConditions)
            Section {
                NutritionLabel(nutrients: recipe.perServing)
            } header: {
                Text("Nutrition per serving")
            } footer: {
                Text(RecipeLibrary.note + " Check labels for allergens. NutraVision is not medical advice.")
            }
            diary
        }
        .navigationTitle("Recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add to plan", systemImage: "calendar.badge.plus") { planning = true }
            }
        }
        .sheet(isPresented: $planning) { AddToPlanSheet(dish: PlannableDish(recipe)) }
    }

    private var ingredients: some View {
        Section {
            Stepper(value: $cooking, in: 1...24) {
                Text(cooking == 1 ? "Makes 1 serving" : "Makes \(cooking) servings")
            }
            ForEach(recipe.ingredients.indices, id: \.self) { i in
                let item = recipe.ingredients[i]
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.food.name)
                    Text(item.measure(factor: Double(cooking) / Double(recipe.servings)))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Ingredients")
        } footer: {
            if cooking != recipe.servings { Text("The steps are written for \(recipe.servings) servings, so adjust their water and times.") }
        }
    }

    private var diary: some View {
        Section("Add to diary") {
            Stepper(value: $portion, in: 0.25...10, step: 0.25) {
                Text("Servings: \(portion, format: .number.precision(.fractionLength(0...2)))")
            }
            Picker("Meal", selection: $meal) {
                ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if let addedTo {
                Label("Added to today's \(addedTo.title.lowercased())", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent2)
            }
            if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            Button {
                add()
            } label: {
                Text(error != nil ? "Retry" : addedTo != nil ? "Add again" : "Add to diary").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent)
            .disabled(saving)
        }
    }

    private func add() {
        guard let userId = Backend.shared.userId else { return }
        saving = true
        error = nil
        addedTo = nil
        // No weight for a serving: it changes as the food cooks.
        let item = FoodItem(name: recipe.title, brand: nil, source: .usda, sourceRef: "recipe:\(recipe.id)",
                            servingDesc: "1 serving", servingGrams: nil, perServing: recipe.perServing)
        // food_logs has no source of its own for recipes, and the nutrition is ours, so "manual" fits.
        let row = FoodLogRow(item: item, userId: userId, date: Date(), meal: meal, servings: portion, source: .manual)
        Task {
            defer { saving = false }
            do {
                try await app.addLogs([row])
                addedTo = row.meal
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// Tips for the reader's own conditions, then the rest folded away, each with the guideline it follows.
private struct RecipeTipsSection: View {
    let recipe: HomeRecipe
    let conditionIds: [String]

    private var ordered: [String] { ConditionCatalog.all.map(\.id).filter { recipe.tips[$0] != nil } }
    private var mine: [String] { ordered.filter(conditionIds.contains) }
    private var others: [String] { ordered.filter { !conditionIds.contains($0) } }

    var body: some View {
        if !ordered.isEmpty {
            Section("Tips") {
                ForEach(mine, id: \.self) { tip($0) }
                if mine.isEmpty {
                    ForEach(others, id: \.self) { tip($0) }
                } else if !others.isEmpty {
                    DisclosureGroup("Tips for other conditions") {
                        ForEach(others, id: \.self) { tip($0) }
                    }
                }
                ForEach(sources, id: \.self) { SourceLink(source: $0) }
            }
        }
    }

    private var sources: [GuidanceSource] {
        var seen = Set<GuidanceSource>()
        return (mine.isEmpty ? others : mine)
            .compactMap { ConditionCatalog.sources(for: $0).first }
            .filter { seen.insert($0).inserted }
    }

    private func tip(_ id: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(ConditionCatalog.condition(id: id).name, systemImage: "lightbulb")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent2)
            Text(recipe.tips[id] ?? "").font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}
