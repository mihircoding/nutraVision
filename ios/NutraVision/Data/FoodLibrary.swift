import Foundation
import NutraCore
import Observation

/// The signed-in user's favorites and saved meals, shared by the screens that show or change them.
@Observable
@MainActor
final class FoodLibrary {
    static let shared = FoodLibrary()

    /// Whose they are: never shown to the next person who signs in on this phone.
    private var owner: UUID?
    private var loadedFavorites: [FavoriteFoodRow]?
    private var loadedMeals: [SavedMealRow]?

    private init() {}

    /// Nil until loaded, newest first.
    var favorites: [FavoriteFoodRow]? { owner == Backend.shared.userId ? loadedFavorites : nil }
    /// Nil until loaded, by name.
    var meals: [SavedMealRow]? { owner == Backend.shared.userId ? loadedMeals : nil }

    func loadFavorites() async throws {
        let user = Backend.shared.userId
        let rows = try await Backend.shared.favoriteFoods()
        if claim(for: user) { loadedFavorites = rows }
    }

    func loadMeals() async throws {
        let user = Backend.shared.userId
        let rows = try await Backend.shared.savedMeals()
        if claim(for: user) { loadedMeals = Self.sorted(rows) }
    }

    /// False when someone else signed in while the rows were on their way.
    private func claim(for user: UUID?) -> Bool {
        guard let user, user == Backend.shared.userId else { return false }
        if owner != user {
            owner = user
            loadedFavorites = nil
            loadedMeals = nil
        }
        return true
    }

    private static func sorted(_ meals: [SavedMealRow]) -> [SavedMealRow] {
        meals.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Favorites

    func isFavorite(_ key: String) -> Bool { favorites?.contains { $0.food.key == key } ?? false }

    func setFavorite(_ food: SavedFood, _ on: Bool) async throws {
        guard let user = Backend.shared.userId else { return }
        if on {
            var copy = food
            copy.id = UUID()
            copy.name = String(food.name.prefix(500))  // the most the database takes
            copy.servings = 1
            let row = FavoriteFoodRow(userId: user, food: copy)
            guard try await Backend.shared.insertFavorite(row) else { return try await loadFavorites() }
            if claim(for: user) { loadedFavorites = [row] + (loadedFavorites ?? []).filter { $0.food.key != copy.key } }
        } else {
            for row in favorites ?? [] where row.food.key == food.key {
                try await Backend.shared.deleteFavorite(id: row.id)
                loadedFavorites?.removeAll { $0.id == row.id }
            }
        }
    }

    // MARK: Saved meals

    /// Returns it as the server keeps it.
    @discardableResult
    func save(_ meal: SavedMealRow, isNew: Bool) async throws -> SavedMealRow {
        let saved = try await Backend.shared.saveMeal(meal, isNew: isNew)
        if claim(for: meal.userId), let known = loadedMeals {
            loadedMeals = Self.sorted(known.filter { $0.id != saved.id } + [saved])
        }
        return saved
    }

    func delete(_ meal: SavedMealRow) async throws {
        try await Backend.shared.deleteSavedMeal(id: meal.id)
        loadedMeals?.removeAll { $0.id == meal.id }
    }

    /// What to check a food by: for an own recipe also its ingredients, as its name alone doesn't show the wheat in it.
    func verdictName(_ name: String, ref: String?) -> String {
        guard let id = SavedMealRow.id(ofRef: ref), let meal = meals?.first(where: { $0.id == id }) else { return name }
        return meal.verdictName
    }
}
