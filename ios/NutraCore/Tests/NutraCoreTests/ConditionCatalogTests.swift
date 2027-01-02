import XCTest
@testable import NutraCore

final class ConditionCatalogTests: XCTestCase {
  func testAdviceHasSources() {
    for sources in [AdviceSources.bloodPressure, AdviceSources.glucose, AdviceSources.weightGain, AdviceSources.symptoms] {
      XCTAssertFalse(sources.isEmpty)
      for s in sources { XCTAssertEqual(s.url.scheme, "https", s.title) }
    }
  }
  func testTableValues() {
    XCTAssertEqual(ConditionCatalog.all.map(\.id), ["general","t2_diabetes","t1_diabetes","hypertension","heart_disease",
      "high_cholesterol","ckd","liver","celiac","weight_loss","hypothyroid","ibs","ibd","eoe","bodybuilding","endurance","pregnancy"])
    let h = ConditionCatalog.condition(id: "hypertension")
    XCTAssertEqual([h.proteinPct, h.carbsPct, h.fatPct, h.sodiumMg, h.satFatPctMax, h.fiberG], [18, 55, 27, 1500, 6, 30])
    let ckd = ConditionCatalog.condition(id: "ckd")
    XCTAssertEqual([ckd.proteinPct, ckd.sodiumMg], [12, 2000])
    XCTAssertEqual(ConditionCatalog.condition(id: "nope").id, "general")
  }
  func testEveryConditionHasUsablePlanAndGuidance() {
    for c in ConditionCatalog.all {
      XCTAssertEqual(c.proteinPct + c.carbsPct + c.fatPct, 100, c.id)
      XCTAssertEqual(Set(c.samplePlan.map(\.meal)), Set(Meal.allCases), c.id)
      let day = c.samplePlan.flatMap(\.items).map(\.nutrients).sum()
      XCTAssertTrue((1400...3400).contains(day.kcal), "\(c.id) kcal \(day.kcal)")
      XCTAssertLessThanOrEqual(day.sodiumMg, c.sodiumMg, c.id)
      XCTAssertFalse(c.recommend.isEmpty || c.avoid.isEmpty || c.summary.isEmpty, c.id)
    }
  }
  func testEveryConditionCitesHTTPSSources() {
    for c in ConditionCatalog.all {
      let sources = ConditionCatalog.sources(for: c.id)
      XCTAssertFalse(sources.isEmpty, c.id)
      for s in sources { XCTAssertEqual(s.url.scheme, "https", "\(c.id) \(s.title)") }
    }
    XCTAssertEqual(ConditionCatalog.calorieMethod.url.scheme, "https")
  }
  func testGlutenInFoodsNamedWithoutWheat() {
    for food in ["Spaghetti, cooked", "Soy sauce", "Ramen", "Butter croissant", "Pretzels", "Turkey sandwich", "Malted milk", "Beer"] {
      XCTAssertTrue(KeywordFlag.gluten.matches(food), food)
    }
    for food in ["Root beer", "Maltodextrin", "Soy milk", "Spaghetti squash", "Pearl millet"] {
      XCTAssertFalse(KeywordFlag.gluten.matches(food), food)
    }
  }
  func testAlcoholInPregnancyAndLiverDisease() {
    for food in ["Red wine", "Vodka", "Rum and coke", "Gin & tonic", "Beer, light"] {
      XCTAssertTrue(KeywordFlag.alcohol.matches(food), food)
      XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches(food), food)
    }
    for food in ["Beef rump steak", "Ginger tea", "Ginger ale", "Root beer", "Red wine vinegar", "Non-alcoholic beer", "Kale salad", "Winesap apple"] {
      XCTAssertFalse(KeywordFlag.alcohol.matches(food), food)
      XCTAssertFalse(KeywordFlag.pregnancyAvoid.matches(food), food)
    }
    XCTAssertEqual(ConditionCatalog.condition(id: "liver").flag, .alcohol)
  }
  func testRawProduceIsFineInPregnancyButRawAnimalFoodsAreNot() {
    for food in ["Apples, raw", "Apple, Red Delicious", "Eggplant, raw", "Delicata squash", "Mushrooms, oyster, raw", "Lambsquarters, raw"] {
      XCTAssertFalse(KeywordFlag.pregnancyAvoid.matches(food), food)
    }
    for food in ["Egg, whole, raw", "Oysters, raw", "Raw milk", "Fish, tuna, raw", "Deli turkey"] {
      XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches(food), food)
    }
  }
  func testKeywordFlags() {
    XCTAssertTrue(KeywordFlag.gluten.matches("Whole Wheat Bread"))
    XCTAssertFalse(KeywordFlag.gluten.matches("Brown rice"))
    XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches("Salmon sashimi"))
    XCTAssertTrue(KeywordFlag.highFodmap.matches("garlic naan"))
    XCTAssertTrue(KeywordFlag.eoeTriggers.matches("Scrambled eggs with cheese"))
    XCTAssertTrue(KeywordFlag.eoeTriggers.matches("Peanut butter toast"))
    XCTAssertFalse(KeywordFlag.eoeTriggers.matches("Roasted eggplant"))
    XCTAssertFalse(KeywordFlag.eoeTriggers.matches("Butternut squash soup with nutmeg"))
    XCTAssertFalse(KeywordFlag.eoeTriggers.matches("Grilled chicken and rice"))
    XCTAssertEqual(ConditionCatalog.condition(id: "celiac").flag, .gluten)
    XCTAssertFalse(KeywordFlag.pregnancyAvoid.matches("Strawberries"))
    XCTAssertFalse(KeywordFlag.gluten.matches("Buckwheat pancakes"))
    XCTAssertFalse(KeywordFlag.gluten.matches("Gluten-free bread"))
    XCTAssertTrue(KeywordFlag.gluten.matches("Rice noodles"))   // documented false positive kept: "noodle" is on the spec list
    XCTAssertTrue(KeywordFlag.highFodmap.matches("Vanilla ice cream"))
    XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches("King mackerel steak"))
  }
  func testPlanItemFlatJSON() throws {
    let item = try JSONDecoder().decode(PlanItem.self, from: #"{"name":"Oats","serving_desc":"1 cup","serving_grams":80,"kcal":300,"protein_g":10,"carbs_g":54,"fat_g":5,"sat_fat_g":1,"sodium_mg":5,"fiber_g":8,"sugar_g":1}"#.data(using: .utf8)!)
    XCTAssertEqual(item.nutrients.fiberG, 8)
    let json = String(data: try JSONEncoder().encode(item), encoding: .utf8)!
    XCTAssertTrue(json.contains("\"fiber_g\":8") && !json.contains("nutrients"))
  }
  func testHarmlessWordsDontHideAnAlcoholicOrGlutenFood() {
    for drink in ["Vodka and ginger ale", "Rum with ginger beer", "Whiskey, root beer"] {
      XCTAssertTrue(KeywordFlag.alcohol.matches(drink), drink)
      XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches(drink), drink)
    }
    XCTAssertTrue(KeywordFlag.gluten.matches("Root beer and pizza"))
    XCTAssertTrue(KeywordFlag.gluten.matches("Spaghetti squash with breadcrumbs"))
  }
  func testEachFoodOnAPlateIsJudgedAlone() {
    XCTAssertTrue(KeywordFlag.gluten.matches("Gluten-free bread\nBeer"))
    XCTAssertFalse(KeywordFlag.gluten.matches("Gluten-free bread\nRice"))
    XCTAssertTrue(KeywordFlag.alcohol.matches("Red wine\nSalad with balsamic vinegar"))
    XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches("Raw oysters\nMushrooms"))
    XCTAssertTrue(KeywordFlag.rawShellfish.matches("Raw oysters\nMushrooms"))
    XCTAssertTrue(KeywordFlag.highFodmap.matches("Rice\nMilk"))
    for food in ["Margaritas", "Lagers"] { XCTAssertTrue(KeywordFlag.alcohol.matches(food), food) }
    for food in ["Pancakes", "Cheeseburger", "Apple pie", "Stuffing"] { XCTAssertTrue(KeywordFlag.gluten.matches(food), food) }
    for food in ["Bunless burger", "Hamburger patty", "Chicken pieces"] { XCTAssertFalse(KeywordFlag.gluten.matches(food), food) }
    for food in ["Cherry tomatoes", "Bean sprouts"] { XCTAssertFalse(KeywordFlag.highFodmap.matches(food), food) }
    XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches("Smoked mackerel"))
  }
  func testKidneyPatientsAreToldAboutPotassium() {
    for food in ["Bananas, raw", "Orange juice", "Mashed potatoes", "French fries", "Tomato soup", "Black beans", "Medjool dates",
                 "Spinach, cooked, boiled", "Avocado toast", "Lentil curry"] {
      XCTAssertTrue(KeywordFlag.highPotassium.matches(food), food)
    }
    for food in ["Apples, raw", "Green beans", "Spinach, raw", "Orange bell pepper", "Mandarin oranges", "White rice", "Potato bread",
                 "Apricots, canned", "Updated recipe"] {
      XCTAssertFalse(KeywordFlag.highPotassium.matches(food), food)
    }
    let banana = HealthVerdict.evaluate(name: "Banana", item: Nutrients(kcal: 105, carbsG: 27, fiberG: 3), targets: .defaults,
                                        dailyGoalKcal: 2000, consumed: .zero, conditionIds: ["hypertension", "ckd"])
    XCTAssertEqual(banana.level, .moderation)
    XCTAssertEqual(banana.reasons.first?.text, "Higher in potassium: keep the portion small")
    for meal in ConditionCatalog.condition(id: "ckd").samplePlan {
      for item in meal.items { XCTAssertFalse(KeywordFlag.highPotassium.matches(item.name), "our own kidney plan: \(item.name)") }
    }
  }
  func testPotassiumAdviceIsTakenBackForKidneyDisease() {
    for id in ["hypertension", "heart_disease"] {
      XCTAssertNotNil(ConditionCatalog.potassiumWarning(for: id, profileConditions: ["ckd", id]), id)
      XCTAssertNil(ConditionCatalog.potassiumWarning(for: id, profileConditions: [id]), id)
    }
    XCTAssertNil(ConditionCatalog.potassiumWarning(for: "ckd", profileConditions: ["ckd"]))
    XCTAssertNil(ConditionCatalog.potassiumWarning(for: "celiac", profileConditions: ["ckd"]))
  }
  func testCommonFoodsTheKeywordsUsedToMiss() {
    for food in ["Danish pastries", "Blueberry muffin", "Hamburger bun", "Toast with jam", "Pita", "Baguette", "Flour tortillas"] {
      XCTAssertTrue(KeywordFlag.gluten.matches(food), food)
    }
    for food in ["Hard cider", "Hard seltzer", "Chardonnay", "Merlot", "IPA", "Pina colada"] {
      XCTAssertTrue(KeywordFlag.alcohol.matches(food), food)
    }
    for food in ["Apple cider", "Seltzer water", "Cocktail sauce", "Shrimp cocktail"] {
      XCTAssertFalse(KeywordFlag.alcohol.matches(food), food)
    }
    for food in ["Ceviche", "Beef carpaccio", "Steak tartare", "Pate, chicken liver", "Prosciutto", "Smoked salmon", "Bigeye tuna"] {
      XCTAssertTrue(KeywordFlag.pregnancyAvoid.matches(food), food)
    }
    XCTAssertFalse(KeywordFlag.pregnancyAvoid.matches("Tartar sauce"))
    for food in ["Black bean soup", "Leek and potato soup", "Hummus", "Cauliflower, steamed", "Cashews"] {
      XCTAssertTrue(KeywordFlag.highFodmap.matches(food), food)
    }
    for food in ["Green beans, cooked", "Beans, snap, green, cooked", "Lactose-free milk", "Almond milk"] {
      XCTAssertFalse(KeywordFlag.highFodmap.matches(food), food)
    }
    for food in ["Mozzarella sticks", "Clam chowder", "Whey protein shake", "Chocolate cake", "Macaroni"] {
      XCTAssertTrue(KeywordFlag.eoeTriggers.matches(food), food)
    }
  }
}
