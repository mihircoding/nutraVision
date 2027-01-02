import Foundation
import NutraCore
import Supabase

// The weekly meal planner (migration 0014). Only the person who made a plan can read it.

/// Anything that can go in the plan: the app's recipes, a person's own recipes and saved meals, or something typed in.
struct PlannableDish: Equatable {
    var name: String
    /// What it is, such as "recipe:<id>" or "saved_meal:<uuid>"; goes to the diary's `source_ref` too. Nil = typed in.
    var sourceRef: String?
    /// Nil when nobody knows. It is then left out of the day's totals, and they say so.
    var perServing: Nutrients?
    var meal: Meal?

    init(name: String, sourceRef: String? = nil, perServing: Nutrients? = nil, meal: Meal? = nil) {
        self.name = name
        self.sourceRef = sourceRef
        self.perServing = perServing
        self.meal = meal
    }

    init(_ recipe: HomeRecipe) {
        self.init(name: recipe.title, sourceRef: Self.recipePrefix + recipe.id, perServing: recipe.perServing, meal: recipe.meal)
    }

    /// A saved meal counts as one serving.
    init(_ saved: SavedMealRow) {
        self.init(name: saved.name, sourceRef: saved.item.sourceRef, perServing: saved.perServing)
    }

    static let recipePrefix = "recipe:"

    /// Set for the app's own recipes: their ingredients go on the grocery list.
    var recipe: HomeRecipe? { Self.recipe(sourceRef) }

    static func recipe(_ sourceRef: String?) -> HomeRecipe? {
        guard let sourceRef, sourceRef.hasPrefix(recipePrefix) else { return nil }
        return RecipeLibrary.recipe(id: String(sourceRef.dropFirst(recipePrefix.count)))
    }
}

struct MealPlanEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var userId: UUID
    var day: String  // `DayKey`
    var meal: Meal
    var name: String
    var servings: Double
    var sourceRef: String?
    var perServing: Nutrients?
    var eaten = false

    enum CodingKeys: String, CodingKey {
        case id, day, meal, name, servings, eaten
        case userId = "user_id"
        case sourceRef = "source_ref"
        case perServing = "per_serving"
    }

    var recipe: HomeRecipe? { PlannableDish.recipe(sourceRef) }
    /// The own recipe or saved meal it is, if that still exists.
    func ownDish(in meals: [SavedMealRow]) -> SavedMealRow? {
        SavedMealRow.id(ofRef: sourceRef).flatMap { id in meals.first { $0.id == id } }
    }
    /// For all its servings. The app's own recipe as it is now, in case its ingredients were corrected.
    var nutrition: Nutrients? { (recipe?.perServing ?? perServing)?.scaled(by: servings) }
}

extension MealPlanEntry {
    init(dish: PlannableDish, userId: UUID, day: String, meal: Meal, servings: Double) {
        self.init(userId: userId, day: day, meal: meal, name: String(dish.name.prefix(200)), servings: servings,
                  sourceRef: dish.sourceRef, perServing: dish.perServing)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        userId = try c.decode(UUID.self, forKey: .userId)
        day = try c.decode(String.self, forKey: .day)
        meal = try c.decode(Meal.self, forKey: .meal)
        name = try c.decode(String.self, forKey: .name)
        servings = try c.decode(Double.self, forKey: .servings)
        sourceRef = try c.decodeIfPresent(String.self, forKey: .sourceRef)
        perServing = try c.decodeIfPresent(Nutrients.self, forKey: .perServing)
        eaten = try c.decode(Bool.self, forKey: .eaten)
    }

    /// Nil as null, so a bulk insert sends the same keys for each row.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(userId, forKey: .userId)
        try c.encode(day, forKey: .day)
        try c.encode(meal, forKey: .meal)
        try c.encode(name, forKey: .name)
        try c.encode(servings, forKey: .servings)
        try c.encode(sourceRef, forKey: .sourceRef)
        try c.encode(perServing, forKey: .perServing)
        try c.encode(eaten, forKey: .eaten)
    }
}

extension Backend {
    /// The days from `first` to `last`, both included.
    func mealPlan(userId: UUID, from first: String, to last: String) async throws -> [MealPlanEntry] {
        try await run {
            try await client.from("meal_plan_entries").select().eq("user_id", value: userId)
                .gte("day", value: first).lte("day", value: last)
                .order("created_at").order("id").execute().value
        }
    }

    /// Safe to call again with the same entries when the reply got lost: the ones already saved are left alone.
    func insertMealPlan(_ entries: [MealPlanEntry]) async throws {
        guard !entries.isEmpty else { return }
        try await run {
            try await client.from("meal_plan_entries")
                .upsert(entries, onConflict: "id", returning: .minimal, ignoreDuplicates: true).execute()
        }
    }

    /// Saves everything that can be changed about an entry.
    func updateMealPlan(_ entry: MealPlanEntry) async throws {
        try await run {
            let changes: [String: AnyJSON] = try [
                "day": .string(entry.day), "meal": .string(entry.meal.rawValue), "name": .string(entry.name),
                "servings": .double(entry.servings), "per_serving": entry.perServing.map { try AnyJSON($0) } ?? .null,
                "eaten": .bool(entry.eaten),
            ]
            try await client.from("meal_plan_entries").update(changes).eq("id", value: entry.id).execute()
        }
    }

    func deleteMealPlan(id: UUID) async throws {
        try await run { try await client.from("meal_plan_entries").delete().eq("id", value: id).execute() }
    }

    /// The rows that weren't in the diary yet.
    fileprivate func insertPlannedFood(_ row: FoodLogRow) async throws -> [FoodLogRow] {
        try await run {
            try await client.from("food_logs").upsert(row, onConflict: "id", ignoreDuplicates: true).execute().value
        }
    }
}

extension AppModel {
    /// "I ate this": logs it on its own day. The diary entry has the plan entry's id, so neither a second tap nor a
    /// second phone can log it twice.
    func logPlanned(_ entry: MealPlanEntry, on date: Date) async throws {
        guard let nutrition = entry.recipe?.perServing ?? entry.perServing else { return }
        try checkSynced(entry)
        var row = FoodLogRow(id: entry.id, userId: entry.userId, loggedAt: FoodLogRow.loggedAt(for: date), meal: entry.meal,
                             name: entry.name, brand: nil, servingDesc: "1 serving", servingGrams: nil,
                             servings: entry.servings, perServing: nutrition, source: .manual, sourceRef: entry.sourceRef)
        row.sendsMinerals = profile?.backendHasMinerals == true
        let added = try await Backend.shared.insertPlannedFood(row)
        DiarySync.shared.keep(added)  // or it would be gone from the diary if the reload below fails
        rollOverIfNeeded()
        if let today {
            let known = Set(today.logs.map(\.id))
            today.logs += added.filter { Calendar.current.isDate($0.loggedAt, inSameDayAs: today.date) && !known.contains($0.id) }
        }
        for food in added { await HealthSync.shared.save(food) }
        try? await reloadToday()
        var eaten = entry
        eaten.eaten = true
        try await Backend.shared.updateMealPlan(eaten)
    }

    /// A change to this diary entry that is still waiting could undo what is done here.
    private func checkSynced(_ entry: MealPlanEntry) throws {
        guard DiarySync.shared.changes.contains(where: { $0.rowId == entry.id }) else { return }
        DiarySync.shared.sendWaiting()
        throw BackendError.message("A change to this food hasn't synced yet. Please try again in a moment.")
    }

    /// Takes it out of the diary again.
    func unlogPlanned(_ entry: MealPlanEntry) async throws {
        try checkSynced(entry)
        // Not through the queue, like the plan itself: the two must not get out of step.
        try await Backend.shared.deleteRows(.food, ids: [entry.id])
        await HealthSync.shared.remove(entry.id)
        try? await reloadToday()
        var planned = entry
        planned.eaten = false
        try await Backend.shared.updateMealPlan(planned)
    }
}

extension SavedMealRow {
    /// Its foods, for the grocery list.
    var ownDish: OwnDish {
        OwnDish(servings: servings, foods: items.map {
            OwnDish.Food(name: $0.name, brand: $0.brand, servingDesc: $0.servingDesc, servingGrams: $0.servingGrams,
                         servings: $0.servings, ref: $0.sourceRef)
        })
    }
}
