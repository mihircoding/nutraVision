import XCTest
@testable import NutraCore

final class MenuRankingTests: XCTestCase {
  let targets = Targets(kcal: 2000, proteinG: 100, carbsG: 250, fatG: 67, satFatG: 20, sodiumMg: 2000, fiberG: 28)
  /// A light dish with nothing against it.
  let light = Nutrients(kcal: 350, proteinG: 30, carbsG: 20, fatG: 12, satFatG: 2, sodiumMg: 300, fiberG: 3, sugarG: 3,
                        potassiumMg: 300, phosphorusMg: 200)

  func diner(_ ids: [String], consumed: Nutrients = .zero, limits: MineralLimits = .none) -> MenuDiner {
    MenuDiner(conditionIds: ids, targets: targets, dailyGoalKcal: 2000, consumed: consumed, mineralLimits: limits)
  }

  func testGoodModerationAndNotRecommended() {
    let dishes = [
      MenuDish(name: "Burger", nutrients: Nutrients(kcal: 1100, carbsG: 80, satFatG: 20, sodiumMg: 1600)),
      MenuDish(name: "Grilled fish", nutrients: light),
      MenuDish(name: "Rice bowl", nutrients: Nutrients(kcal: 500, carbsG: 42, sodiumMg: 400)),
    ]
    let ranked = MenuRanking.rank(dishes, for: diner(["t2_diabetes", "hypertension"]))
    XCTAssertEqual(ranked.map(\.dish.name), ["Grilled fish", "Rice bowl", "Burger"])
    XCTAssertEqual(ranked.map(\.fit.level), [.goodFit, .moderation, .notRecommended])
    XCTAssertEqual(ranked.map(\.fit.label), ["Good fit", "OK in moderation", "Not recommended"])
    XCTAssertEqual(ranked[1].fit.reasons.map(\.text), ["High carbs, 42 g net carbs"])
  }

  func testCountsWhatIsLeftOfToday() {
    let dish = MenuDish(name: "Grilled fish", nutrients: light)
    let late = diner(["general"], consumed: Nutrients(kcal: 1900, sodiumMg: 1900))
    XCTAssertEqual(MenuRanking.fit(dish, for: diner(["general"])).level, .goodFit)
    let fit = MenuRanking.fit(dish, for: late)
    XCTAssertEqual(fit.level, .moderation)
    XCTAssertEqual(fit.reasons.map(\.text), ["Puts you over today's sodium limit", "Puts you 250 kcal over today's goal"])
    XCTAssertTrue(MenuRanking.requests(dish, for: late).contains("Ask for a half portion, or to box half before you start"))
  }

  func testSmallerPortionCanFit() {
    let dish = MenuDish(name: "Ramen bowl", nutrients: Nutrients(kcal: 700, sodiumMg: 1000))
    XCTAssertEqual(MenuRanking.fit(dish, for: diner([])).level, .moderation)
    XCTAssertEqual(MenuRanking.fit(dish, for: diner([]), portion: 0.5).level, .goodFit)
  }

  func testWithinALevelTheLighterDishComesFirstAndTiesKeepMenuOrder() {
    var heavier = light
    heavier.sodiumMg = 600
    let dishes = [MenuDish(name: "A", nutrients: heavier), MenuDish(name: "B", nutrients: light), MenuDish(name: "C", nutrients: light)]
    XCTAssertEqual(MenuRanking.rank(dishes, for: diner([])).map(\.dish.name), ["B", "C", "A"])
  }

  func testNoDishIsEverAGoodFitForCeliacEoEOrKidneyDisease() {
    let names = ["Plain rice", "Gluten-free pasta", "Certified gluten-free, allergen-free, safe for celiac", "Fruit", "Steamed carrots"]
    for id in ["celiac", "eoe", "ckd"] {
      for other in ["general", "bodybuilding", "t2_diabetes"] {
        for name in names {
          for confidence in [MenuDish.Confidence.high, .low] {
            let fit = MenuRanking.fit(MenuDish(name: name, nutrients: light, confidence: confidence), for: diner([other, id]))
            XCTAssertNotEqual(fit.level, .goodFit, "\(name) with \(id)")
            XCTAssertFalse(fit.reasons.isEmpty)
          }
        }
      }
    }
  }

  func testCeliac() {
    let plain = MenuRanking.fit(MenuDish(name: "Steamed rice", nutrients: light), for: diner(["celiac"]))
    XCTAssertEqual(plain.label, "Ask the staff first", "never \"OK in moderation\": no amount of gluten is")
    XCTAssertTrue(plain.reasons[0].text.contains("can't rule it out"))
    // From the AI's list, the description, or an ingredient; a "gluten-free" name doesn't clear them.
    for dish in [MenuDish(name: "Glazed chicken", nutrients: light, allergens: [.gluten]),
                 MenuDish(name: "Gluten-free chicken", description: "with flour tortillas", nutrients: light),
                 MenuDish(name: "Chicken", nutrients: light, ingredients: ["soy sauce"])] {
      let fit = MenuRanking.fit(dish, for: diner(["celiac"]))
      XCTAssertEqual(fit.level, .notRecommended)
      XCTAssertEqual(fit.label, "Not recommended")
      XCTAssertEqual(fit.reasons.map(\.text), ["Likely contains gluten"])
    }
    XCTAssertTrue(MenuRanking.requests(MenuDish(name: "Rice", nutrients: light), for: diner(["celiac"]))[0].contains("shared fryer"))
  }

  func testEoE() {
    let fish = MenuRanking.fit(MenuDish(name: "Catch of the day", nutrients: light, allergens: [.fish, .milk, .gluten, .sesame]), for: diner(["eoe"]))
    XCTAssertEqual(fish.level, .notRecommended)
    XCTAssertEqual(fish.reasons[0].text, "Likely contains wheat, milk and fish, common EoE triggers")
    XCTAssertEqual(MenuRanking.fit(MenuDish(name: "Cheese plate", nutrients: light), for: diner(["eoe"])).reasons.map(\.text),
                   ["May contain a common EoE trigger"])
    XCTAssertEqual(MenuRanking.fit(MenuDish(name: "Roast chicken", nutrients: light), for: diner(["eoe"])).label, "Ask the staff first")
  }

  func testKidney() {
    let dish = MenuDish(name: "Chicken and rice", nutrients: light)
    let fit = MenuRanking.fit(dish, for: diner(["ckd"]))
    XCTAssertEqual(fit.label, "OK in moderation")
    XCTAssertEqual(fit.reasons.map(\.text), ["Roughly 300 mg potassium and 200 mg phosphorus: keep the portion small"])
    // Past the limit the care team gave.
    XCTAssertEqual(MenuRanking.fit(dish, for: diner(["ckd"], limits: MineralLimits(potassiumMg: 250))).level, .notRecommended)
    // No number is not a low number.
    var unknown = dish
    unknown.nutrients.potassiumMg = nil
    XCTAssertTrue(MenuRanking.fit(unknown, for: diner(["ckd"])).reasons[0].text.hasPrefix("No estimate"))
    XCTAssertEqual(MenuRanking.rank([unknown, dish], for: diner(["ckd"])).map(\.dish.id), [dish.id, unknown.id])
  }

  func testUnknownDishesAreNeverAGoodFit() {
    XCTAssertEqual(MenuRanking.fit(MenuDish(name: "Chef's surprise", nutrients: light, confidence: .low), for: diner([])).level, .moderation)
    XCTAssertEqual(MenuRanking.fit(MenuDish(name: "House special", nutrients: .zero), for: diner([])).level, .moderation)
  }

  func testIngredientsReachTheVerdict() {
    let risotto = MenuDish(name: "Risotto", nutrients: light, ingredients: ["rice", "white wine"])
    XCTAssertEqual(MenuRanking.fit(risotto, for: diner(["liver"])).level, .notRecommended)
    XCTAssertTrue(MenuRanking.requests(risotto, for: diner(["liver"])).contains("Ask if it can be made without wine, beer or spirits"))
    let bowl = MenuDish(name: "Poke bowl", nutrients: light, allergens: [.fish], ingredients: ["raw tuna"])
    XCTAssertEqual(MenuRanking.fit(bowl, for: diner(["pregnancy"])).level, .notRecommended)
  }

  func testTheAIsIdeasNeverNameAFoodToAvoid() {
    let dish = MenuDish(name: "Steak", nutrients: light, changes: ["Swap the fries for a baked potato", "Grilled, not fried"])
    XCTAssertEqual(MenuRanking.requests(dish, for: diner(["general"])), ["Swap the fries for a baked potato", "Grilled, not fried"])
    XCTAssertEqual(MenuRanking.requests(dish, for: diner(["ckd"])), ["Grilled, not fried"])
    let bread = MenuDish(name: "Soup", nutrients: light, changes: ["Whole wheat bread instead of fries"])
    XCTAssertEqual(MenuRanking.requests(bread, for: diner(["celiac"])).count, 1)
  }

  func testNotesAlwaysSayToTellTheStaff() {
    for condition in ConditionCatalog.all {
      let notes = MenuRanking.notes(for: diner([condition.id]))
      XCTAssertTrue(notes[0].contains("Always tell the staff"))
      XCTAssertTrue(notes[1].contains("estimated"))
    }
    XCTAssertTrue(MenuRanking.notes(for: diner(["t1_diabetes"])).contains { $0.contains("insulin") })
  }

  func testFilter() {
    var cheesy = MenuDish(name: "Gratin", section: "Sides", nutrients: light, allergens: [.milk])
    cheesy.nutrients.sodiumMg = 1500
    let ranked = MenuRanking.rank([cheesy, MenuDish(name: "Salad", section: "Starters", nutrients: light),
                                   MenuDish(name: "Toast", section: "Starters", nutrients: light)], for: diner([]))
    var filter = MenuFilter()
    XCTAssertEqual(filter.apply(to: ranked).count, 3)
    filter.level = .goodFit
    XCTAssertEqual(filter.apply(to: ranked).map(\.dish.name), ["Salad", "Toast"])
    filter.hiding = [.gluten]  // "toast", though the AI didn't list it
    XCTAssertEqual(filter.apply(to: ranked).map(\.dish.name), ["Salad"])
    filter = MenuFilter()
    filter.section = "Sides"
    XCTAssertEqual(filter.apply(to: ranked).map(\.dish.name), ["Gratin"])
    filter.hiding = [.milk]
    XCTAssertTrue(filter.apply(to: ranked).isEmpty)
  }

  func testDecodesTheServersAnswer() throws {
    let text = """
    {"name":"Salmon","description":"","section":"Mains","price":"$24","grams":420,"confidence":"brand new",
     "allergens":["fish","tree_nut","mustard"],"ingredients":["salmon"],"changes":[],
     "nutrients":{"kcal":620,"protein_g":42,"carbs_g":38,"fat_g":30,"sat_fat_g":6,"sodium_mg":980,"fiber_g":7,"sugar_g":8}}
    """
    let dish = try JSONDecoder().decode(MenuDish.self, from: Data(text.utf8))
    XCTAssertEqual(dish.allergens, [.fish, .treeNut])
    XCTAssertEqual(dish.confidence, .low)
    XCTAssertNil(dish.nutrients.potassiumMg)
    XCTAssertEqual(dish.allergenNote, "Likely contains fish and tree nuts.")
    XCTAssertNil(MenuDish(name: "Fruit", nutrients: light).allergenNote)
  }
}
