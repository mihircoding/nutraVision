import XCTest
@testable import NutraCore

/// What each diet label promises, checked against the ingredients. If one fails, fix the recipe, not the test.
final class HomeRecipeTests: XCTestCase {
  private let all = RecipeLibrary.all

  private func recipes(_ id: String) -> [HomeRecipe] { RecipeLibrary.recipes(for: id) }

  private func targets(_ id: String) -> Targets {
    let stats = BodyStats(sex: .unspecified, birthDate: nil, heightCm: nil, weightKg: nil, activity: .light)
    return TargetCalculator.targets(stats: stats, conditionIds: [id], weeklyRateKg: 0)
  }

  // MARK: coverage

  func testEveryConditionAndStyleHasAtLeastFiveRecipes() {
    for condition in ConditionCatalog.all {
      XCTAssertGreaterThanOrEqual(recipes(condition.id).count, 5, condition.id)
    }
    for style in RecipeStyle.allCases {
      XCTAssertGreaterThanOrEqual(all.filter(style.includes).count, 5, style.rawValue)
    }
    for meal in Meal.allCases {
      XCTAssertGreaterThanOrEqual(all.filter { $0.meal == meal }.count, 10, meal.rawValue)
    }
    XCTAssertGreaterThanOrEqual(all.count, 50)
  }

  func testRecipesAreComplete() {
    let conditionIds = Set(ConditionCatalog.all.map(\.id))
    XCTAssertEqual(Set(all.map(\.id)).count, all.count, "two recipes share an id")
    XCTAssertEqual(Set(all.map(\.title)).count, all.count, "two recipes share a title")
    for r in all {
      XCTAssertTrue(r.conditions.isSubset(of: conditionIds), "\(r.id) has a tag that isn't a condition")
      XCTAssertTrue(Set(r.tips.keys).isSubset(of: conditionIds), "\(r.id) has a tip for an unknown condition")
      XCTAssertTrue(r.servings > 0 && r.minutes > 0 && r.ingredients.count >= 3 && r.steps.count >= 2, r.id)
      XCTAssertFalse(r.summary.isEmpty || r.steps.contains(where: \.isEmpty), r.id)
      XCTAssertEqual(Set(r.ingredients.map(\.food.name)).count, r.ingredients.count, "\(r.id) lists an ingredient twice")
      for i in r.ingredients { XCTAssertTrue(i.grams > 0 && i.amount > 0, "\(r.id): \(i.food.name)") }
    }
  }

  func testEveryConditionHasATip() {
    for condition in ConditionCatalog.all where condition.id != "general" {
      XCTAssertTrue(recipes(condition.id).contains { $0.tips[condition.id] != nil }, condition.id)
    }
  }

  // MARK: nutrition

  func testNutritionIsAddedUpFromIngredients() throws {
    let r = try XCTUnwrap(RecipeLibrary.recipe(id: "apple-peanut-butter"))
    // 182 g of apple (52 kcal, 107 mg potassium), 32 g of peanut butter (598, 558), 0.6 g of cinnamon (247, 431), for two.
    XCTAssertEqual(r.perServing.kcal, (182 * 0.52 + 32 * 5.98 + 0.6 * 2.47) / 2, accuracy: 0.01)
    XCTAssertEqual(r.perServing.potassiumMg ?? 0, (182 * 1.07 + 32 * 5.58 + 0.6 * 4.31) / 2, accuracy: 0.01)
  }

  func testIngredientValuesArePlausible() {
    var names: [Int: String] = [:]
    for food in all.flatMap(\.ingredients).map(\.food) {
      let n = food.per100g
      XCTAssertEqual(names[food.fdcId, default: food.name], food.name, "two foods share USDA id \(food.fdcId)")
      names[food.fdcId] = food.name
      XCTAssertNotNil(n.potassiumMg, food.name)
      XCTAssertNotNil(n.phosphorusMg, food.name)
      XCTAssertLessThanOrEqual(n.proteinG + n.carbsG + n.fatG, 101, food.name)
      XCTAssertLessThanOrEqual(n.satFatG, n.fatG, food.name)
      XCTAssertLessThanOrEqual(n.fiberG, n.carbsG + 0.01, food.name)
      // Calories follow from the macros, fiber counting for less. Catches a shifted column. The slack is for
      // vinegar (its acid has calories too) and baking powder.
      let most = 4.3 * n.proteinG + 4.2 * n.carbsG + 9.1 * n.fatG + 20
      let least = 2.4 * n.proteinG + 3.0 * (n.carbsG - n.fiberG) + 8.0 * n.fatG - 30
      XCTAssertTrue((least...most).contains(n.kcal), "\(food.name): \(n.kcal) not in \(least)...\(most)")
    }
  }

  func testServingsAreMealSized() {
    for r in all {
      let range: ClosedRange<Double> = r.meal == .snack ? 50...350 : 120...650
      XCTAssertTrue(range.contains(r.perServing.kcal), "\(r.id): \(r.perServing.kcal) kcal")
    }
  }

  // MARK: the app's own verdict

  func testEveryRecipeIsAGoodFitForEachOfItsConditions() {
    for condition in ConditionCatalog.all {
      let t = targets(condition.id)
      for r in recipes(condition.id) {
        let plain = HealthVerdict.evaluate(name: r.title, item: r.perServing, targets: t, dailyGoalKcal: t.kcal,
                                           consumed: .zero, conditionIds: [condition.id])
        let verdict = r.verdict(plain, conditionIds: [condition.id])
        XCTAssertEqual(verdict.level, .goodFit, "\(condition.id) / \(r.id): \(verdict.reasons.map(\.text))")
      }
    }
  }

  /// With two conditions the stricter targets apply, and every recipe offered for both must still pass.
  func testRecipesForTwoConditionsPassForBoth() {
    let ids = ConditionCatalog.all.map(\.id).filter { $0 != "general" }
    for a in ids {
      for b in ids where b != a {
        let stats = BodyStats(sex: .unspecified, birthDate: nil, heightCm: nil, weightKg: nil, activity: .light)
        let t = TargetCalculator.targets(stats: stats, conditionIds: [a, b], weeklyRateKg: 0)
        for r in RecipeLibrary.recipes(forAll: [a, b]) {
          let v = HealthVerdict.evaluate(name: r.title, item: r.perServing, targets: t, dailyGoalKcal: t.kcal,
                                         consumed: .zero, conditionIds: [a, b])
          XCTAssertNotEqual(v.level, .notRecommended, "\(a)+\(b) / \(r.id): \(v.reasons.map(\.text))")
        }
      }
    }
  }

  // MARK: allergens and gluten

  /// The labels in RecipeFoods.swift against the plain words in each name.
  func testFoodsDeclareTheAllergensInTheirNames() {
    let words: [(Allergen, [String])] = [
      (.milk, ["milk", "yogurt", "cheese", "feta", "butter,", "cream"]),
      (.egg, ["egg "]), (.egg, ["eggs", "egg whites"]),
      (.wheat, ["wheat", "bread", "pasta", "pita"]),
      (.soy, ["tofu", "edamame", "tamari", "soy", "tempeh"]),
      (.peanut, ["peanut"]),
      (.treeNut, ["almond", "walnut", "pecan", "cashew", "hazelnut", "pistachio"]),
      (.fish, ["salmon", "cod", "tilapia", "tuna", "trout"]),
      (.shellfish, ["shrimp", "crab", "prawn"]),
      (.sesame, ["sesame", "tahini"]),
    ]
    for food in all.flatMap(\.ingredients).map(\.food) {
      let name = food.name.lowercased()
      for (allergen, list) in words where list.contains(where: name.contains) {
        if allergen == .milk && (name.contains("almond") || name.contains("peanut")) { continue }
        XCTAssertTrue(food.contains.contains(allergen), "\(food.name) doesn't declare \(allergen.title)")
      }
    }
  }

  func testCeliacAndGlutenFree() {
    XCTAssertEqual(Set(recipes("celiac").map(\.id)), Set(all.filter(RecipeStyle.glutenFree.includes).map(\.id)))
    for r in recipes("celiac") {
      XCTAssertFalse(KeywordFlag.gluten.matches(r.title), r.title)
      for i in r.ingredients {
        XCTAssertFalse(i.food.hasGluten || i.food.contains.contains(.wheat), "\(r.id): \(i.food.name)")
        XCTAssertFalse(KeywordFlag.gluten.matches(i.food.name), "\(r.id): \(i.food.name)")
        let name = i.food.name.lowercased()
        for word in ["wheat", "barley", "rye ", "malt", "couscous", "seitan", "shoyu"] {
          XCTAssertFalse(name.contains(word), "\(r.id): \(i.food.name)")
        }
        // These come in versions with gluten, so the recipe must ask for the one without.
        for word in ["oats", "tamari", "tortilla", "noodle"] where name.contains(word) {
          XCTAssertTrue(name.contains("gluten-free"), "\(r.id): \(i.food.name)")
        }
      }
    }
  }

  func testEoERecipesHaveNoneOfTheSixTriggers() {
    let triggers: Set<Allergen> = [.milk, .wheat, .egg, .soy, .peanut, .treeNut, .fish, .shellfish]
    for r in recipes("eoe") {
      XCTAssertTrue(triggers.isDisjoint(with: r.allergens), "\(r.id): \(r.allergenText)")
      XCTAssertFalse(KeywordFlag.eoeTriggers.matches(r.title), r.title)
      for i in r.ingredients {
        XCTAssertFalse(KeywordFlag.eoeTriggers.matches(i.food.name), "\(r.id): \(i.food.name)")
      }
    }
  }

  func testPlantAndDairyFreeStyles() {
    let meat = ["chicken", "turkey", "beef", "sirloin", "pork", "salmon", "cod ", "tilapia", "tuna", "shrimp", "fish", "gelatin", "broth"]
    let dairy = ["yogurt", "cheese", "feta", "1% milk", "whey", "cream"]
    for r in all {
      for name in r.ingredients.map({ $0.food.name.lowercased() }) {
        if RecipeStyle.vegetarian.includes(r) { XCTAssertFalse(meat.contains(where: name.contains), "\(r.id): \(name)") }
        if RecipeStyle.vegan.includes(r) {
          XCTAssertFalse((meat + dairy + ["egg ", "eggs", "honey"]).contains(where: name.contains), "\(r.id): \(name)")
        }
        if RecipeStyle.dairyFree.includes(r) { XCTAssertFalse(dairy.contains(where: name.contains), "\(r.id): \(name)") }
      }
      if RecipeStyle.vegan.includes(r) {
        XCTAssertTrue(RecipeStyle.vegetarian.includes(r) && RecipeStyle.dairyFree.includes(r), r.id)
      }
    }
  }

  // MARK: conditions

  func testIBSRecipesAreLowFodmap() {
    let never = ["onion", "garlic", "wheat", "honey", "mushroom", "cauliflower", "lentil", "chickpeas", "black beans",
                 "northern beans", "yogurt", "1% milk", "apple,", "apples", "dates"]
    for r in recipes("ibs") {
      XCTAssertEqual(r.highFodmapFoods, [], r.id)
      XCTAssertFalse(KeywordFlag.highFodmap.matches(r.title), r.title)
      for i in r.ingredients {
        XCTAssertFalse(KeywordFlag.highFodmap.matches(i.food.name), "\(r.id): \(i.food.name)")
        XCTAssertFalse(never.contains(where: i.food.name.lowercased().contains), "\(r.id): \(i.food.name)")
      }
    }
  }

  func testPregnancyRecipesAreSafe() {
    for r in recipes("pregnancy") {
      XCTAssertFalse(KeywordFlag.pregnancyAvoid.matches(r.title), r.title)
      for i in r.ingredients {
        let name = i.food.name.lowercased()
        XCTAssertFalse(KeywordFlag.pregnancyAvoid.matches(i.food.name), "\(r.id): \(i.food.name)")
        for word in ["liver", "albacore", "white tuna", "ham", "bacon", "sausage", "smoked", "sprouts", "extract"] {
          XCTAssertFalse(name.contains(word), "\(r.id): \(i.food.name)")
        }
        // Soft cheese is the one that matters most, and its name must say so.
        if name.contains("feta") { XCTAssertTrue(name.contains("pasteurized"), r.id) }
      }
    }
  }

  func testNoRecipeUsesAlcoholOrASaltSubstitute() {
    for r in all {
      let text = ([r.title, r.summary] + r.ingredients.map(\.food.name)).joined(separator: "\n").lowercased()
      XCTAssertFalse(r.ingredients.contains { KeywordFlag.alcohol.matches($0.food.name) }, r.id)
      XCTAssertFalse(text.contains("potassium chloride") || text.contains("vanilla extract"), r.id)
    }
  }

  func testKidneyRecipesStayLow() {
    for r in recipes("ckd") {
      let limits = KidneyServing.limits(r.meal)
      let n = r.perServing
      XCTAssertLessThanOrEqual(n.sodiumMg, limits.sodiumMg, "\(r.id) sodium")
      XCTAssertLessThanOrEqual(n.potassiumMg ?? .infinity, limits.potassiumMg, "\(r.id) potassium")
      XCTAssertLessThanOrEqual(n.phosphorusMg ?? .infinity, limits.phosphorusMg, "\(r.id) phosphorus")
      XCTAssertLessThanOrEqual(n.proteinG, 22, "\(r.id) protein")
    }
  }

  func testBloodPressureRecipesAreLowInSodium() {
    for id in ["hypertension", "heart_disease", "liver"] {
      for r in recipes(id) { XCTAssertLessThanOrEqual(r.perServing.sodiumMg, r.meal == .snack ? 200 : 500, "\(id) / \(r.id)") }
    }
  }

  func testIBDRecipesAreGentle() {
    for r in recipes("ibd") {
      XCTAssertTrue(r.ingredients.allSatisfy(\.food.isGentle), "\(r.id): \(r.ingredients.filter { !$0.food.isGentle }.map(\.food.name))")
      XCTAssertLessThanOrEqual(r.perServing.fiberG, 5, r.id)
      XCTAssertTrue(r.steps.joined(separator: " ").localizedCaseInsensitiveContains("soft"), "\(r.id) isn't cooked until soft")
    }
  }

  func testThyroidRecipesHaveNoSoy() {
    for r in recipes("hypothyroid") { XCTAssertFalse(r.allergens.contains(.soy), r.id) }
  }

  func testGoalRecipesMatchTheirGoal() {
    for r in recipes("weight_loss") {
      XCTAssertLessThanOrEqual(r.perServing.kcal, r.meal == .snack ? 250 : 450, r.id)
    }
    for r in recipes("bodybuilding") {
      XCTAssertGreaterThanOrEqual(r.perServing.proteinG, r.meal == .snack ? 12 : 20, r.id)
    }
    for r in recipes("endurance") {
      let n = r.perServing
      XCTAssertGreaterThanOrEqual(n.carbsG * 4 / n.kcal, r.meal == .snack ? 0.4 : 0.35, r.id)
      XCTAssertGreaterThanOrEqual(n.carbsG, r.meal == .snack ? 18 : 40, r.id)
    }
  }

  // MARK: cooking

  func testStepsGiveSafeCookingTemperatures() {
    let needed: [(words: [String], temperature: String)] = [
      (["chicken", "ground turkey"], "165°F (74°C)"),
      (["pork", "salmon fillet", "cod fillet", "tilapia", "shrimp", "sirloin"], "145°F"),
    ]
    for r in all {
      let steps = r.steps.joined(separator: " ")
      for i in r.ingredients {
        let name = i.food.name.lowercased()
        for rule in needed where rule.words.contains(where: name.contains) {
          XCTAssertTrue(steps.contains(rule.temperature), "\(r.id): no \(rule.temperature) for \(i.food.name)")
        }
        if name == "eggs" || name == "egg whites" {
          XCTAssertTrue(steps.contains("160°F") || steps.contains("yolks are firm"), "\(r.id): how long to cook the eggs?")
        }
      }
      if r.conditions.contains("pregnancy"), r.ingredients.contains(where: { $0.food.name.contains("steak") }) {
        XCTAssertTrue(steps.contains("160°F"), "\(r.id): beef cooked right through in pregnancy")
      }
    }
  }

  func testMeasuresScale() {
    let oats = RecipeIngredient(.oats, 60, 0.75, "cup")
    XCTAssertEqual(oats.measure(), "3/4 cup (60 g)")
    XCTAssertEqual(oats.measure(factor: 2), "1 1/2 cups (120 g)")
    XCTAssertEqual(RecipeIngredient(.egg, 100, 2, "large").measure(factor: 0.5), "1 large (50 g)")
    XCTAssertEqual(RecipeIngredient(.garlic, 3, 1, "clove").measure(factor: 3), "3 cloves (9 g)")
    XCTAssertEqual(RecipeIngredient(.oliveOil, 4.5, 1, "tsp").measure(factor: 1.0 / 3), "1/3 tsp (1.5 g)")
    XCTAssertEqual(KitchenAmount.text(0.97), "1")
    XCTAssertEqual(KitchenAmount.text(.nan), "0")
  }

  /// A cup that weighs as much as two cups would make the nutrition wrong by half.
  func testMeasuresMatchTheirWeight() {
    var gramsPerUnit: [String: Double] = [:]
    for r in all {
      for i in r.ingredients {
        let key = "\(i.food.name), \(i.unit)"
        let each = i.grams / i.amount
        if let known = gramsPerUnit[key] {
          XCTAssertEqual(each / known, 1, accuracy: 0.2, "\(r.id): \(key) is \(each) g here and \(known) g elsewhere")
        } else { gramsPerUnit[key] = each }
        if i.unit == "oz" { XCTAssertEqual(each, 28.35, accuracy: 1, "\(r.id): \(key)") }
      }
    }
  }

  // MARK: what the app shows

  func testConflictsNameTheProblem() throws {
    let barley = try XCTUnwrap(RecipeLibrary.recipe(id: "mushroom-barley-pot"))
    let good = Verdict(level: .goodFit, reasons: [VerdictReason(severity: .good, text: "Good source of fiber")])
    XCTAssertEqual(barley.verdict(good, conditionIds: ["celiac"]).level, .notRecommended)
    XCTAssertEqual(barley.verdict(good, conditionIds: ["celiac"]).reasons.first?.text, "Contains gluten")
    XCTAssertEqual(barley.verdict(good, conditionIds: ["ibs"]).level, .moderation)
    XCTAssertEqual(barley.verdict(good, conditionIds: ["hypertension"]), good)

    let salad = try XCTUnwrap(RecipeLibrary.recipe(id: "egg-dill-pita"))
    XCTAssertEqual(salad.conflicts(with: ["eoe"]).map(\.text), ["Common EoE triggers: milk, egg, wheat"])
    let bowl = try XCTUnwrap(RecipeLibrary.recipe(id: "black-bean-sweet-potato-bowl"))
    XCTAssertTrue(bowl.conflicts(with: ["ckd"]).first?.text.contains("potassium") ?? false)
    XCTAssertFalse(RecipeLibrary.recipes(for: "hypertension", alsoHaving: ["hypertension", "ckd"]).contains(bowl))
  }

  func testSuggestionsSuitEveryCondition() {
    let both = RecipeLibrary.recipes(forAll: ["ckd", "celiac"])
    XCTAssertFalse(both.isEmpty)
    XCTAssertTrue(both.allSatisfy { $0.conditions.isSuperset(of: ["ckd", "celiac"]) })
    XCTAssertEqual(RecipeLibrary.recipes(forAll: []).count, all.count)
  }

  func testSearch() {
    XCTAssertEqual(RecipeLibrary.search("  ", in: all).count, all.count)
    XCTAssertTrue(RecipeLibrary.search("SALMON broccoli", in: all).contains { $0.id == "lemon-salmon-broccoli-rice" })
    XCTAssertTrue(RecipeLibrary.search("xyzzy", in: all).isEmpty)
  }
}
