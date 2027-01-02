import XCTest
@testable import NutraCore

final class GroceryListTests: XCTestCase {
    func testEveryIngredientHasAnAisleAndASize() {
        for food in RecipeLibrary.foods { XCTAssertTrue(GroceryShelf.lists(food), "\(food.name) is missing from GroceryFoods.swift") }
    }

    /// One batch of any recipe never asks for a silly amount.
    func testAmountsAreShopFriendly() {
        for recipe in RecipeLibrary.all {
            let batch = CookedBatch.all(in: [PlannedFood(recipe: recipe, day: 0, meal: recipe.meal, servings: Double(recipe.servings))])
            let items = GroceryList.items(for: batch, pounds: true)
            XCTAssertEqual(items.count, recipe.ingredients.count, recipe.id)
            for item in items {
                let count = Int(item.buy.prefix { $0.isNumber }) ?? 0
                XCTAssertTrue((1...8).contains(count), "\(recipe.id): \(item.name), \(item.buy)")
            }
        }
    }

    func testAmountsAddUpAcrossRecipes() throws {
        let soup = try XCTUnwrap(RecipeLibrary.recipe(id: "red-lentil-carrot-soup"))
        let other = try XCTUnwrap(RecipeLibrary.all.first { r in
            r.id != soup.id && r.ingredients.contains { $0.food.fdcId == RecipeFood.carrot.fdcId }
        })
        func carrots(_ r: HomeRecipe) -> Double { r.ingredients.first { $0.food.fdcId == RecipeFood.carrot.fdcId }?.grams ?? 0 }
        let foods = [PlannedFood(recipe: soup, day: 0, meal: .lunch, servings: Double(soup.servings)),
                     PlannedFood(recipe: other, day: 1, meal: other.meal, servings: 2 * Double(other.servings))]
        let items = GroceryList.items(for: CookedBatch.all(in: foods), pounds: false)
        let item = try XCTUnwrap(items.first { $0.id == RecipeFood.carrot.fdcId })
        XCTAssertEqual(item.grams, carrots(soup) + 2 * carrots(other), accuracy: 0.01)
        XCTAssertEqual(Set(items.map(\.id)).count, items.count)
    }

    func testRounding() {
        let onion = GroceryShelf.place(.onion).1
        XCTAssertEqual(GroceryList.text(80, onion, pounds: true), "1 medium")
        XCTAssertEqual(GroceryList.text(115, onion, pounds: true), "1 medium")
        XCTAssertEqual(GroceryList.text(160, onion, pounds: true), "2 medium")
        XCTAssertEqual(GroceryList.text(454, .weight, pounds: true), "1 lb")
        XCTAssertEqual(GroceryList.text(500, .weight, pounds: true), "1 1/4 lb")
        XCTAssertEqual(GroceryList.text(30, .weight, pounds: true), "1/4 lb")
        XCTAssertEqual(GroceryList.text(227, .weight, pounds: false), "250 g")
        XCTAssertEqual(GroceryList.text(1210, .weight, pounds: false), "1.25 kg")
        XCTAssertEqual(GroceryList.text(510, GroceryShelf.place(.chickpeas).1, pounds: false), "2 15-oz cans")
    }

    func testWhatIsCookedOrPastIsNotBoughtAgain() throws {
        let recipe = try XCTUnwrap(RecipeLibrary.all.first { $0.servings == 4 })
        func food(_ day: Int, eaten: Bool = false) -> PlannedFood {
            var food = PlannedFood(recipe: recipe, day: day, meal: recipe.meal, servings: 1)
            food.eaten = eaten
            return food
        }
        XCTAssertEqual(GroceryList.batches(in: [food(0), food(1)], from: 0).map(\.toCook), [2])
        XCTAssertEqual(GroceryList.batches(in: [food(0, eaten: true), food(1)], from: 1).count, 0, "the leftovers are in the fridge")
        XCTAssertEqual(GroceryList.batches(in: [food(0)], from: 1).count, 0)
        XCTAssertEqual(GroceryList.batches(in: [food(0), food(6)], from: 3).map(\.day), [6])
    }

    func testText() {
        let recipe = RecipeLibrary.all[0]
        let batch = CookedBatch.all(in: [PlannedFood(recipe: recipe, day: 0, meal: recipe.meal, servings: 1)])
        let text = GroceryList.text(title: "Groceries", items: GroceryList.items(for: batch, pounds: true), own: ["Paper towels"])
        XCTAssertTrue(text.hasPrefix("Groceries\n\n"))
        XCTAssertTrue(text.hasSuffix("Other\n- Paper towels"))
        for item in recipe.ingredients { XCTAssertTrue(text.contains("- \(item.food.name): "), item.food.name) }
    }
}
