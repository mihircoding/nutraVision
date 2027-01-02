import NutraCore
import SwiftUI

enum RecipeFilter: Hashable {
    case forYou, all
    case condition(String)
    case style(RecipeStyle)

    var title: String {
        switch self {
        case .forYou: return "For you"
        case .all: return "All recipes"
        case .condition(let id): return ConditionCatalog.condition(id: id).name
        case .style(let style): return style.title
        }
    }

    func recipes(conditionIds: [String]) -> [HomeRecipe] {
        switch self {
        case .forYou: return RecipeLibrary.recipes(forAll: conditionIds)
        case .all: return RecipeLibrary.all
        case .condition(let id): return RecipeLibrary.recipes(for: id)
        case .style(let style): return RecipeLibrary.all.filter(style.includes)
        }
    }
}

struct RecipesView: View {
    @Environment(AppModel.self) private var app
    @State private var filter: RecipeFilter
    @State private var meal: Meal?
    @State private var search = ""

    /// Starts with the recipes for the reader's own conditions.
    init(filter: RecipeFilter = .forYou) {
        _filter = State(initialValue: filter)
    }

    private var conditionIds: [String] { ConditionCatalog.normalized(app.profile?.conditions ?? []) }

    private var shown: [HomeRecipe] {
        let inFilter = filter.recipes(conditionIds: conditionIds)
        return RecipeLibrary.search(search, in: inFilter).filter { meal == nil || $0.meal == meal }
    }

    var body: some View {
        List {
            Section {
                dietMenu
                Picker("Meal", selection: $meal) {
                    Text("All").tag(Meal?.none)
                    ForEach(Meal.allCases, id: \.self) { Text($0.title).tag(Meal?.some($0)) }
                }
                .pickerStyle(.segmented)
            } footer: {
                if filter == .forYou { Text(forYouNote) }
            }
            if shown.isEmpty {
                Section {
                    Text("No recipes match. Try another diet or meal.").foregroundStyle(.secondary)
                    if filter != .all || meal != nil || !search.isEmpty {
                        Button("Show all recipes") {
                            filter = .all
                            meal = nil
                            search = ""
                        }
                    }
                }
            } else {
                Section {
                    ForEach(shown) { HomeRecipeLink(recipe: $0) }
                } header: {
                    Text(shown.count == 1 ? "1 recipe" : "\(shown.count) recipes")
                } footer: {
                    Text("The label on each recipe compares one serving with your targets and what you have eaten today. " + RecipeLibrary.note)
                }
            }
        }
        .navigationTitle("Recipes")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: "Recipe or ingredient")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { MealPlannerView() } label: { Label("Meal planner", systemImage: "calendar") }
            }
        }
    }

    private var dietMenu: some View {
        Menu {
            Picker("Diet", selection: $filter) {
                Text(RecipeFilter.forYou.title).tag(RecipeFilter.forYou)
                Text(RecipeFilter.all.title).tag(RecipeFilter.all)
            }
            Picker("Ways of eating", selection: $filter) {
                ForEach(RecipeStyle.allCases) { Text($0.title).tag(RecipeFilter.style($0)) }
            }
            Picker("Conditions", selection: $filter) {
                ForEach(ConditionCatalog.all.filter { $0.id != "general" }) { Text($0.name).tag(RecipeFilter.condition($0.id)) }
            }
        } label: {
            HStack {
                Text("Diet").foregroundStyle(Color.primary)
                Spacer()
                Text(filter.title)
                Image(systemName: "chevron.up.chevron.down").font(.footnote)
            }
        }
        .accessibilityLabel("Diet")
        .accessibilityValue(filter.title)
        .accessibilityIdentifier("recipe-diet")
    }

    private var forYouNote: String {
        let names = conditionIds.filter { $0 != "general" }.map { ConditionCatalog.condition(id: $0).name }
        switch names.count {
        case 0: return "Add a condition in Profile & Goals to see recipes made for it."
        case 1: return "Written for \(names[0])."
        default: return "These suit all your conditions: \(names.joined(separator: ", "))."
        }
    }
}

/// One recipe in a list, opening its page.
struct HomeRecipeLink: View {
    let recipe: HomeRecipe

    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationLink {
            RecipeDetailView(recipe: recipe)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: recipe.meal.recipeIcon).foregroundStyle(Theme.accent).frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(recipe.title).font(.headline)
                    Text(recipe.summary).font(.footnote).foregroundStyle(.secondary)
                    Text(facts).font(.caption).foregroundStyle(.secondary)
                    let level = app.verdict(for: recipe).level
                    Label(level.rawValue, systemImage: "circle.fill").font(.caption.bold()).foregroundStyle(level.color)
                }
            }
        }
    }

    private var facts: String {
        let n = recipe.perServing
        return "\(recipe.minutes) min · \(Int(n.kcal.rounded())) kcal · \(Int(n.proteinG.rounded())) g protein"
    }
}

/// A few of the library's recipes on a condition's page.
struct ConditionRecipesSection: View {
    let conditionId: String

    @Environment(AppModel.self) private var app

    var body: some View {
        let recipes = RecipeLibrary.recipes(for: conditionId, alsoHaving: app.profile?.conditions ?? [])
        if !recipes.isEmpty {
            Section("Recipes") {
                ForEach(recipes.prefix(3)) { HomeRecipeLink(recipe: $0) }
                NavigationLink("All \(ConditionCatalog.condition(id: conditionId).name) recipes") {
                    RecipesView(filter: conditionId == "general" ? .all : .condition(conditionId))
                }
            }
        }
    }
}

extension AppModel {
    /// The verdict on a recipe: the usual one, lowered when an ingredient doesn't suit one of the person's conditions.
    func verdict(for recipe: HomeRecipe, portion: Double = 1) -> Verdict {
        recipe.verdict(verdict(name: recipe.title, item: recipe.perServing.scaled(by: portion)),
                       conditionIds: profile?.conditions ?? [])
    }
}

extension Meal {
    var recipeIcon: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "carrot.fill"
        }
    }
}
