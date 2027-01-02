import XCTest
@testable import NutraCore

final class GroceryOwnFoodsTests: XCTestCase {
    private func food(_ name: String, _ grams: Double?, ref: String? = nil, brand: String? = nil, desc: String = "100 g", servings: Double = 1) -> OwnDish.Food {
        OwnDish.Food(name: name, brand: brand, servingDesc: desc, servingGrams: grams, servings: servings, ref: ref)
    }

    private func items(_ own: [String: OwnDish], _ planned: [(String, Double)], pounds: Bool = false) -> [GroceryItem] {
        let foods = planned.enumerated().map { PlannedFood(day: $0.offset, meal: .dinner, recipeId: $0.element.0, servings: $0.element.1, nutrition: nil) }
        return GroceryList.items(for: GroceryList.batches(in: foods, own: own, from: 0), own: own, pounds: pounds)
    }

    func testTheSameFoodIsAddedToTheAppsRecipes() throws {
        let soup = try XCTUnwrap(RecipeLibrary.recipe(id: "red-lentil-carrot-soup"))
        let inSoup = try XCTUnwrap(soup.ingredients.first { $0.food.fdcId == RecipeFood.carrot.fdcId }).grams
        let own = ["myrecipe:1": OwnDish(servings: 2, foods: [food("Carrot", 100, ref: String(RecipeFood.carrot.fdcId)), food("carrots", 50, ref: "999")])]
        let list = items(own, [(soup.id, Double(soup.servings)), ("myrecipe:1", 2)])
        let carrots = list.filter { $0.name.lowercased().contains("carrot") }
        XCTAssertEqual(carrots.map(\.grams), [inSoup + 150])
        XCTAssertEqual(carrots.first?.aisle, .produce)
        XCTAssertEqual(carrots.first?.name, RecipeFood.carrot.name)
    }

    func testServingsAndLeftovers() {
        let own = ["myrecipe:1": OwnDish(servings: 4, foods: [food("Chutney", 100, servings: 4)])]
        XCTAssertEqual(items(own, [("myrecipe:1", 1), ("myrecipe:1", 1)]).map(\.grams), [200], "two of four servings")
        var eaten = PlannedFood(day: 0, meal: .dinner, recipeId: "myrecipe:1", servings: 1, nutrition: nil, eaten: true)
        let left = PlannedFood(day: 1, meal: .dinner, recipeId: "myrecipe:1", servings: 1, nutrition: nil)
        XCTAssertTrue(GroceryList.batches(in: [eaten, left], own: own, from: 1).isEmpty, "the leftovers are in the fridge")
        eaten.eaten = false
        XCTAssertEqual(GroceryList.batches(in: [eaten, left], own: own, from: 0).count, 1)
    }

    func testDishesInsideDishes() {
        let appRecipe = RecipeLibrary.all[0]
        let own = [
            "myrecipe:a": OwnDish(servings: 1, foods: [food("Sauce", nil, ref: "myrecipe:b", desc: "1 serving", servings: 2),
                                                       food(appRecipe.title, nil, ref: "recipe:" + appRecipe.id, desc: "1 serving")]),
            "myrecipe:b": OwnDish(servings: 4, foods: [food("Chutney", 100, servings: 2)]),
            "myrecipe:loop": OwnDish(servings: 1, foods: [food("Itself", nil, ref: "myrecipe:loop", desc: "1 serving"), food("Chutney", 10)]),
        ]
        let list = items(own, [("myrecipe:a", 1)])
        XCTAssertEqual(list.first { $0.name == "Chutney" }?.grams, 100, "two of the sauce's four servings")
        XCTAssertEqual(list.count, 1 + appRecipe.ingredients.count)
        XCTAssertEqual(items(own, [("myrecipe:loop", 1)]).map(\.name), ["Chutney"], "ends")
    }

    func testFoodsWithoutAWeight() {
        let own = ["myrecipe:1": OwnDish(servings: 1, foods: [
            food("Grandma's bread", nil, desc: "1 slice", servings: 2), food("Oat drink", 200, desc: "200 ml", servings: 1.5),
            food("Jam", 20, brand: "Acme", desc: "1 tbsp (20 g)"), food("jam", 20, brand: "ACME", desc: "1 tbsp (20 g)"), food("Nothing", 100, servings: 0),
        ])]
        let list = items(own, [("myrecipe:1", 1)])
        XCTAssertEqual(list.map(\.buy), ["2 × 1 slice", "40 g", "300 ml"])
        XCTAssertEqual(list.map(\.uses), [nil, nil, nil])
        XCTAssertEqual(Set(list.map(\.id)).count, 3)
        XCTAssertTrue(list.allSatisfy { $0.id < 0 })
        XCTAssertEqual(list.map(\.id), items(own, [("myrecipe:1", 1)]).map(\.id), "ticks are kept by id")
        XCTAssertEqual(GroceryNeeds.stableId("jam"), GroceryNeeds.stableId("jam"))
    }

    func testAmountsAndAisles() {
        let own = ["myrecipe:1": OwnDish(servings: 1, foods: [
            food("Cheese, cheddar", 100, servings: 2), food("Butter, salted", 100, servings: 5), food("Mystery", 100, servings: 0.05),
        ])]
        let list = items(own, [("myrecipe:1", 1)], pounds: true)
        XCTAssertEqual(list.map(\.buy), ["1 1/4 lb", "8 oz", "under 10 g"])
        XCTAssertEqual(list.map(\.aisle), [.dairyAndEggs, .dairyAndEggs, .other])
    }

    func testAPlannedDishThatIsGone() {
        XCTAssertTrue(items([:], [("myrecipe:gone", 1)]).isEmpty)
    }
}
