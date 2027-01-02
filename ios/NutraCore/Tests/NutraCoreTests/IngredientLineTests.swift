import XCTest
@testable import NutraCore

final class IngredientLineTests: XCTestCase {
    /// Line, food, grams (nil = can't be told).
    private func check(_ line: String, _ food: String, _ grams: Double?, tolerance: Double = 0.03, file: StaticString = #filePath, at: UInt = #line) {
        let parsed = IngredientLine(line)
        XCTAssertEqual(parsed.food.lowercased(), food, "food of: \(line)", file: file, line: at)
        let found = parsed.weight?.grams
        guard let grams else { return XCTAssertNil(found, "weight of: \(line)", file: file, line: at) }
        XCTAssertEqual(found ?? -1, grams, accuracy: max(grams * tolerance, 0.06), "weight of: \(line)", file: file, line: at)
    }

    func testFractionsAndDecimals() {
        check("1 cup all-purpose flour", "all-purpose flour", 125)
        check("1/2 cup sugar", "sugar", 100)
        check("½ cup sugar", "sugar", 100)
        check("1½ cups sugar", "sugar", 300)
        check("1 ½ cups sugar", "sugar", 300)
        check("1 1/2 cups sugar", "sugar", 300)
        check("1-1/2 cups sugar", "sugar", 300)
        check("1 and 1/2 cups sugar", "sugar", 300)
        check("1⁄2 cup sugar", "sugar", 100)
        check("1.5 cups sugar", "sugar", 300)
        check("1,5 kg potatoes", "potatoes", 1500)
        check("1,000 g potatoes", "potatoes", 1000)
        check(".5 cup sugar", "sugar", 100)
        check("half a cup of sugar", "sugar", 100)
        check("one cup sugar", "sugar", 200)
        check("a dozen eggs", "eggs", 600)
        check("2 dozen eggs", "eggs", 1200)
    }

    func testRanges() {
        for line in ["2-3 carrots", "2 - 3 carrots", "2 to 3 carrots", "2–3 carrots", "2 or 3 carrots"] { check(line, "carrots", 152.5) }
        check("1/4-1/2 cup sugar", "sugar", 75)
        XCTAssertEqual(IngredientLine("2-3 eggs").weight?.confidence, .check)
        check("1 - 14 oz can chickpeas", "chickpeas", 397)  // one can, not 1 to 14
    }

    func testUnits() {
        check("200g spaghetti", "spaghetti", 200)
        check("200 grams of spaghetti", "spaghetti", 200)
        check("1 lb. ground beef", "ground beef", 454)
        check("2 pounds boneless, skinless chicken breasts, cut into strips", "boneless skinless chicken breasts", 907)
        check("3 Tbsp olive oil", "olive oil", 40.5)
        check("3 T olive oil", "olive oil", 40.5)
        check("3 t olive oil", "olive oil", 13.5)
        check("2 tbsp. honey", "honey", 42.4)
        check("250ml whole milk", "whole milk", 258)
        check("8 fl oz milk", "milk", 244)
        check("8 fluid ounces milk", "milk", 244)
        check("1 pint heavy cream", "heavy cream", 476)
        check("1 quart chicken broth", "chicken broth", 960)
        check("1 stick unsalted butter, softened", "unsalted butter", 113)
        check("pinch of salt", "salt", 0.38)
        check("a pinch of salt", "salt", 0.38)
        check("3 cloves garlic, minced", "garlic", 9)
        check("3 garlic cloves", "garlic cloves", 9)
        check("2 slices bacon", "bacon", 56)
        check("1 cup plus 2 tablespoons sugar", "sugar", 225)
        check("1 heaping cup sugar", "sugar", 200)
    }

    func testPacks() {
        check("1 (14 oz) can black beans", "black beans", 397)
        check("1 (14.5-ounce) can diced tomatoes", "diced tomatoes", 411)
        check("2 (15 oz) cans black beans, drained and rinsed", "black beans", 510)
        check("1 14-ounce can coconut milk", "coconut milk", 397)
        check("1 14.5 oz. can crushed tomatoes", "crushed tomatoes", 411)
        check("1 can (15 oz) chickpeas", "chickpeas", 425)
        check("2 cans (15 oz each) chickpeas", "chickpeas", 850)
        check("2 x 400g tins chopped tomatoes", "chopped tomatoes", 800)
        check("1 can chickpeas", "chickpeas", 425)
        check("1 (8 oz) package cream cheese", "cream cheese", 227)
        check("4 (6-ounce) salmon fillets", "salmon fillets", 680)
        check("4 salmon fillets (6 oz each)", "salmon fillets", 680)
        check("4 chicken breasts, about 6 ounces each", "chicken breasts", 680)
        check("1 (3 pound) whole chicken", "whole chicken", 1361)
        check("1 jar pasta sauce", "pasta sauce", nil)
    }

    func testTheLinesOwnWeightWins() {
        check("1 cup (120 g) all-purpose flour", "all-purpose flour", 120)
        check("1 cup/120g all-purpose flour", "all-purpose flour", 120)
        check("120 g / 1 cup flour", "flour", 120)
        check("7 oz (200 g) feta", "feta", 198)
        check("3 carrots (about 200 g), sliced", "carrots", 200)
        check("2 cups spinach (60g)", "spinach", 60)
        XCTAssertEqual(IngredientLine("1 cup (120 g) flour").weight?.confidence, .good)
    }

    func testPieces() {
        check("2 large eggs", "eggs", 100)
        check("2 eggs, beaten", "eggs", 100)
        check("1 small onion, diced", "onion", 77)
        check("1 large yellow onion", "yellow onion", 143)
        check("1 onion", "onion", 110)
        check("Juice of 1 lemon", "lemon juice", 45)
        check("2 limes, juiced", "limes juice", 60)
        check("zest of 1 orange", "orange zest", 6)
        check("4 corn tortillas", "corn tortillas", 96)
        check("1 2-inch piece ginger, grated", "ginger", nil)
        check("1 9-inch pie crust", "pie crust", nil)
    }

    func testNoAmountIsNeverZero() {
        for (line, food) in [("Salt and pepper to taste", "salt and pepper"), ("Salt, to taste", "salt"), ("salt", "salt"), ("Cooking spray", "cooking spray"),
                             ("Fresh parsley, for garnish", "fresh parsley"), ("a few basil leaves", "a few basil leaves"), ("Olive oil, as needed", "olive oil"),
                             ("0 cups sugar", "sugar")] {
            check(line, food, nil)
        }
        check("1 cup dragon scales", "dragon scales", nil)
        check("3 dragon scales", "dragon scales", nil)
        check("2% milk", "2% milk", nil)
        check("1 cup 2% milk", "2% milk", 244)
    }

    func testAmountAtTheEnd() {
        check("Flour - 200 g", "flour", 200)
        check("Butter: 50g", "butter", 50)
        check("Salt, 1 tsp", "salt", 6.1)
        check("Milk 1 cup", "milk", 244)
    }

    func testNames() {
        check("▢ 1 cup sugar", "sugar", 200)
        check("• 2 tbsp butter or margarine", "butter", 28.4)
        check("1 tbsp olive or vegetable oil", "olive oil", 13.5)
        check("1 red or white onion", "red onion", 110)
        check("1 cup sugar, divided, plus more for dusting", "sugar", 200)
        check("For the dressing: 2 tbsp olive oil", "olive oil", 27)
        check("1 tsp vanilla extract (optional)", "vanilla extract", 4.3)
        check("1 cup jalapeños", "jalapeños", 90)
        check("", "", nil)
        check("()", "", nil)
        XCTAssertNil(IngredientLine("1/0 cup sugar").weight)
        check("99999999999999999999 cups sugar", "99999999999999999999 cups sugar", nil)
    }

    /// What surely is the same is known without a search. Salt, cans and cooking make it another food.
    func testKnownFoods() {
        func id(_ line: String) -> Int? { IngredientLine(line).known?.fdcId }
        XCTAssertEqual(id("2 large yellow onions, chopped"), RecipeFood.onion.fdcId)
        XCTAssertEqual(id("3 garlic cloves"), RecipeFood.garlic.fdcId)
        XCTAssertEqual(id("2 tbsp extra-virgin olive oil"), RecipeFood.oliveOil.fdcId)
        XCTAssertEqual(id("1 lb boneless skinless chicken breast"), RecipeFood.chickenBreast.fdcId)
        for line in ["1 tsp garlic powder", "1 tsp onion powder", "2 cups cooked rice", "2 cups rice, cooked", "1 can black beans", "1 can diced tomatoes",
                     "1 cup crushed tomatoes", "1 tsp crushed red pepper", "salted almonds", "1 cup peanut butter", "1 cup tomato sauce", "2 tbsp soy sauce",
                     "1 tbsp butter", "1 sweet potato pie", "1 cup cottage cheese"] {
            XCTAssertNil(id(line), line)
        }
        XCTAssertEqual(IngredientLine("1 cup rice").known?.confidence, .check, "white or brown?")
        for food in IngredientFoods.all {
            guard let known = IngredientLine("1 cup " + food.names[0]).known else { continue }
            XCTAssertFalse(known.name.localizedCaseInsensitiveContains("gluten-free") || known.name.contains("no salt"), known.name)
        }
    }

    func testCansAndBones() {
        XCTAssertEqual(IngredientLine("1 can diced tomatoes").query, "tomatoes red ripe canned packed in tomato juice")
        XCTAssertEqual(IngredientLine("1 (14 oz) can hearts of palm").query, "hearts palm canned")
        check("400 ml tin coconut milk", "coconut milk", 382)
        check("8 bone-in, skin-on chicken thighs (about 3 pounds)", "bone-in skin-on chicken thighs", 1361)
        XCTAssertNil(IngredientLine("8 bone-in, skin-on chicken thighs").known, "ours have no skin")
        XCTAssertEqual(IngredientLine("3 pounds bone-in chicken thighs").weight?.confidence, .check)
        check("small handful of basil leaves", "basil leaves", 12)
    }

    func testUncountedLinesHideMinerals() {
        XCTAssertFalse(IngredientLine.hidesMinerals([]))
        XCTAssertFalse(IngredientLine.hidesMinerals(["Salt, to taste", "Kosher salt and freshly ground black pepper", "salt & pepper"]))
        for line in ["Salt substitute, to taste", "a handful of spinach or so", "pepper jack", "()"] { XCTAssertTrue(IngredientLine.hidesMinerals([line]), line) }
    }

    func testWater() {
        XCTAssertTrue(IngredientLine("2 cups water").isWater)
        XCTAssertTrue(IngredientLine("1 cup warm water (110°F)").isWater)
        XCTAssertTrue(IngredientLine("1/2 cup ice cubes").isWater)
        XCTAssertFalse(IngredientLine("1 cup coconut water").isWater)
        XCTAssertFalse(IngredientLine("1 can water chestnuts").isWater)
    }

    func testHeadings() {
        for line in ["For the sauce:", "Topping:", "INGREDIENTS", "For the crust"] { XCTAssertTrue(IngredientLine.isHeading(line), line) }
        for line in ["Salt", "2 eggs:", "Parsley, for the garnish", "-", "Topping: parmesan"] { XCTAssertFalse(IngredientLine.isHeading(line), line) }
    }

    /// The cup and piece weights agree with the ones our own recipes were written with.
    func testWeightsAgreeWithTheRecipes() {
        let volumes = ["cup": 236.6, "tbsp": 14.79, "tsp": 4.93]
        var checked = 0
        for food in IngredientFoods.all {
            guard let app = food.food, let cup = food.cup else { continue }
            for item in RecipeLibrary.all.flatMap(\.ingredients) where item.food.fdcId == app.fdcId {
                guard let volume = volumes[item.unit], item.grams >= 2 else { continue }
                let ratio = item.amount * volume / 236.6 * cup / item.grams
                // Salt, tomatoes and some leaves come in coarser and finer cuts.
                XCTAssertTrue((0.6...1.6).contains(ratio), "\(food.names[0]): \(cup) g a cup, but \(item.grams) g for \(item.amount) \(item.unit)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 200)
    }

    func testNoNameIsListedTwice() {
        var seen: [String: String] = [:]
        for food in IngredientFoods.all {
            for name in food.names {
                let key = IngredientName.key(name, keepingAll: true)
                XCTAssertNil(seen[key].flatMap { $0 == food.names[0] ? nil : $0 }, "\(name) is under \(food.names[0]) too")
                seen[key] = food.names[0]
            }
        }
    }

    // MARK: Choosing a search result

    private func best(_ line: String, _ names: [String], branded: Set<Int> = []) -> (String, MatchConfidence)? {
        let found = IngredientLine(line).bestMatch(in: names.enumerated().map { .init(name: $1, isBranded: branded.contains($0)) })
        return found.map { (names[$0.index], $0.confidence) }
    }

    func testQueries() {
        XCTAssertEqual(IngredientLine("1 cup all-purpose flour").query, "wheat flour white all-purpose enriched")
        XCTAssertEqual(IngredientLine("2 cups finely chopped fresh pineapple sage").query, "pineapple sage")
        XCTAssertNil(IngredientLine("2 cups water").query)
        XCTAssertNil(IngredientLine("2 cups").query)
    }

    func testTheBestSearchResult() {
        let flour = best("1 cup flour", ["Flour, rice, white", "Wheat flour, white, all-purpose, enriched, bleached", "Cookies, flour, white"])
        XCTAssertEqual(flour?.0, "Wheat flour, white, all-purpose, enriched, bleached")
        XCTAssertEqual(flour?.1, .good)
        let pork = best("1 lb pork chops", ["Pork chops, breaded, fried, frozen", "Pork, chop, raw", "Soup, pork"])
        XCTAssertEqual(pork?.0, "Pork, chop, raw")
        let brand = best("1 cup mango chutney", ["Mango Chutney Hot", "Chutney, mango"], branded: [0])
        XCTAssertEqual(brand?.0, "Chutney, mango")
        XCTAssertEqual(best("1 cup mango chutney", ["Mango Chutney"], branded: [0])?.1, .check, "a brand is one of many")
        XCTAssertNil(best("1 cup mango chutney", ["Mango, raw", "Beef"]), "another food is no match")
        XCTAssertNil(best("1 cup mango chutney", []))
    }
}
