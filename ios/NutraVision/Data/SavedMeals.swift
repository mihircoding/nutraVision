import Foundation
import NutraCore
import Supabase

// Favorites, saved meals and the person's own recipes (migration 0013).

/// A copy of a food with an amount, kept inside a favorite, a saved meal or a recipe.
struct SavedFood: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name: String
    var brand: String?
    var servingDesc: String
    var servingGrams: Double?
    var servings = 1.0
    var perServing: Nutrients
    var source: FoodSource
    var sourceRef: String?
    /// See `FoodItem.missing`.
    var missing: [String]?

    var total: Nutrients { perServing.scaled(by: servings) }
    var key: String { FoodKey.of(name: name, brand: brand) }

    enum CodingKeys: String, CodingKey {
        case id, name, brand, servings, source, missing
        case servingDesc = "serving_desc"
        case servingGrams = "serving_grams"
        case perServing = "per_serving"
        case sourceRef = "source_ref"
    }
}

extension SavedFood {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        servingDesc = try c.decodeIfPresent(String.self, forKey: .servingDesc) ?? ""
        servingGrams = try c.decodeIfPresent(Double.self, forKey: .servingGrams)
        servings = try c.decodeIfPresent(Double.self, forKey: .servings) ?? 1
        perServing = try c.decode(Nutrients.self, forKey: .perServing)
        // A source that only a newer app version knows must not hide the whole list.
        source = (try? c.decode(FoodSource.self, forKey: .source)) ?? .manual
        sourceRef = try c.decodeIfPresent(String.self, forKey: .sourceRef)
        missing = try c.decodeIfPresent([String].self, forKey: .missing)
    }

    init(item: FoodItem, servings: Double, source: FoodSource) {
        self.init(name: item.name, brand: item.brand, servingDesc: item.servingDesc, servingGrams: item.servingGrams,
                  servings: servings, perServing: item.perServing, source: source, sourceRef: item.sourceRef, missing: item.missing)
    }

    init(log: FoodLogRow) {
        self.init(name: log.name, brand: log.brand, servingDesc: log.servingDesc, servingGrams: log.servingGrams,
                  servings: log.servings, perServing: log.perServing, source: log.source, sourceRef: log.sourceRef,
                  missing: log.source == .manual ? nil : log.perServing.likelyMissing)
    }

    /// For the food screen, which takes the amount apart.
    var item: FoodItem {
        FoodItem(name: name, brand: brand, source: source == .barcode ? .off : .usda, sourceRef: sourceRef ?? id.uuidString,
                 servingDesc: servingDesc, servingGrams: servingGrams, perServing: perServing, missing: missing)
    }
}

struct FavoriteFoodRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var food: SavedFood

    enum CodingKeys: String, CodingKey {
        case id, food
        case userId = "user_id"
    }
}

/// Foods saved under one name. A meal is logged food by food; a recipe is one food, by the serving.
struct SavedMealRow: Codable, Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable { case meal, recipe }

    static let maxItems = 100
    static let maxName = 120

    var id = UUID()
    var userId: UUID
    var kind: Kind
    var name: String
    /// How many servings a recipe makes; 1 for a meal.
    var servings = 1.0
    var items: [SavedFood]

    enum CodingKeys: String, CodingKey {
        case id, kind, name, servings, items
        case userId = "user_id"
    }

    /// Of one serving of a recipe, or the whole meal. Potassium and phosphorus only when every food lists them.
    var perServing: Nutrients { items.map(\.total).completeSum().scaled(by: 1 / max(servings, 0.01)) }

    /// What some of the foods leave out, so the total is too low.
    var missing: [String] { items.flatMap { ($0.missing ?? []) + ($0.perServing.carbsLookMissing ? ["carbs"] : []) } }

    /// The name and every food in it, for the verdict's warnings about ingredients.
    var verdictName: String { ([name] + items.map(\.name)).joined(separator: "\n") }

    private static let refPrefix = "myrecipe:"
    private var ref: String { Self.refPrefix + id.uuidString }

    /// The saved meal a diary entry came from.
    static func id(ofRef ref: String?) -> UUID? {
        guard let ref, ref.hasPrefix(refPrefix) else { return nil }
        return UUID(uuidString: String(ref.dropFirst(refPrefix.count)))
    }

    /// The whole thing as one food.
    var item: FoodItem {
        FoodItem(name: name, brand: nil, source: .usda, sourceRef: ref, servingDesc: kind == .recipe ? "1 serving" : "1 meal",
                 servingGrams: nil, perServing: perServing, missing: missing.isEmpty ? nil : missing)
    }

    /// The diary entries for `portion` servings of a recipe or times the meal. They are copies: changing the meal later
    /// leaves them as they are.
    func logRows(portion: Double, date: Date, meal: Meal) -> [FoodLogRow] {
        switch kind {
        case .recipe:
            return [FoodLogRow(item: item, userId: userId, date: date, meal: meal, servings: portion, source: .manual)]
        case .meal:
            return items.map {
                FoodLogRow(userId: userId, loggedAt: FoodLogRow.loggedAt(for: date), meal: meal, name: $0.name, brand: $0.brand,
                           servingDesc: $0.servingDesc, servingGrams: $0.servingGrams, servings: $0.servings * portion,
                           perServing: $0.perServing, source: $0.source, sourceRef: $0.sourceRef)
            }
        }
    }
}

extension FoodLogRow {
    /// The same food as a new entry.
    func copied(loggedAt: Date, meal: Meal? = nil) -> FoodLogRow {
        var copy = self
        copy.id = UUID()
        copy.loggedAt = loggedAt
        copy.meal = meal ?? self.meal
        copy.scanId = nil
        return copy
    }
}

extension Backend {
    /// The signed-in user's latest diary entries, newest first.
    func recentLogs(limit: Int = 500) async throws -> [FoodLogRow] {
        guard let userId else { return [] }
        return try await run {
            try await client.from("food_logs").select().eq("user_id", value: userId)
                .order("logged_at", ascending: false).limit(limit).execute().value
        }
    }

    // MARK: Several diary entries at once

    private static let idsPerRequest = 100  // they go in the URL, which the server refuses when it gets too long

    /// Nil leaves the time or the meal as it is. Returns the entries as they are now.
    func moveFoodLogs(ids: [UUID], loggedAt: Date?, meal: Meal?) async throws -> [FoodLogRow] {
        guard loggedAt != nil || meal != nil else { return [] }
        let change = MovedFoodLog(loggedAt: loggedAt, meal: meal)
        var moved: [FoodLogRow] = []
        for start in stride(from: 0, to: ids.count, by: Self.idsPerRequest) {
            let batch = Array(ids[start..<min(start + Self.idsPerRequest, ids.count)])
            let rows: [FoodLogRow] = try await run {
                try await client.from("food_logs").update(change).in("id", values: batch).execute().value
            }
            moved += rows
        }
        return moved
    }

    func deleteFoodLogs(ids: [UUID]) async throws {
        for start in stride(from: 0, to: ids.count, by: Self.idsPerRequest) {
            let batch = Array(ids[start..<min(start + Self.idsPerRequest, ids.count)])
            try await run { try await client.from("food_logs").delete().in("id", values: batch).execute() }
        }
    }

    // MARK: Favorites and saved meals

    func favoriteFoods() async throws -> [FavoriteFoodRow] {
        try await run {
            try await client.from("favorite_foods").select().order("created_at", ascending: false).execute().value
        }
    }

    /// False when it already was one, from another phone or a try whose reply got lost.
    func insertFavorite(_ favorite: FavoriteFoodRow) async throws -> Bool {
        try await run { () async throws -> Bool in
            do {
                try await client.from("favorite_foods").insert(favorite).execute()
                return true
            } catch let error as PostgrestError where error.code == "23505" {
                return false
            }
        }
    }

    func deleteFavorite(id: UUID) async throws {
        try await run { try await client.from("favorite_foods").delete().eq("id", value: id).execute() }
    }

    func savedMeals() async throws -> [SavedMealRow] {
        try await run { try await client.from("saved_meals").select().order("created_at", ascending: false).execute().value }
    }

    func saveMeal(_ meal: SavedMealRow, isNew: Bool) async throws {
        try await run { () async throws -> Void in
            if isNew {
                do {
                    try await client.from("saved_meals").insert(meal).execute()
                    return
                } catch let error as PostgrestError where error.code == "23505" {}  // saved by a try whose reply got lost
            }
            let edit: [String: AnyJSON] = try [
                "name": .string(meal.name), "servings": .double(meal.servings), "items": AnyJSON(meal.items),
            ]
            let updated: [SavedMealRow] = try await client.from("saved_meals").update(edit)
                .eq("id", value: meal.id).execute().value
            if updated.isEmpty { throw BackendError.message("This was deleted on another device.") }
        }
    }

    func deleteSavedMeal(id: UUID) async throws {
        try await run { try await client.from("saved_meals").delete().eq("id", value: id).execute() }
    }
}

private struct MovedFoodLog: Encodable, Sendable {
    let loggedAt: Date?
    let meal: Meal?

    enum CodingKeys: String, CodingKey {
        case meal
        case loggedAt = "logged_at"
    }
}

extension AppModel {
    /// Moves entries to another day (nil = same day) or meal. Apple Health has no update, so its copies are replaced.
    func moveLogs(_ rows: [FoodLogRow], to date: Date?, meal: Meal?) async throws {
        let moved = try await Backend.shared.moveFoodLogs(ids: rows.map(\.id), loggedAt: date.map { FoodLogRow.loggedAt(for: $0) }, meal: meal)
        for row in moved {
            await HealthSync.shared.remove(row.id)
            await HealthSync.shared.save(row)
        }
        try? await reloadToday()
    }

    func deleteLogs(_ rows: [FoodLogRow]) async throws {
        try await Backend.shared.deleteFoodLogs(ids: rows.map(\.id))
        for row in rows { await HealthSync.shared.remove(row.id) }
        try? await reloadToday()
    }
}
