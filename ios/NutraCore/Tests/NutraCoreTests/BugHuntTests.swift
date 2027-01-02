import XCTest
@testable import NutraCore

final class BugHuntTests: XCTestCase {
  private func verdict(_ name: String, _ ids: [String], _ item: Nutrients = Nutrients(kcal: 150, sodiumMg: 50)) -> Verdict {
    HealthVerdict.evaluate(name: name, item: item, targets: Targets(kcal: 2000, proteinG: 100, carbsG: 250, fatG: 65, satFatG: 20, sodiumMg: 2000, fiberG: 30),
                           dailyGoalKcal: 2000, consumed: .zero, conditionIds: ids)
  }

  func testCommonFoodsWithGluten() {
    for food in ["Beef burrito", "Cheese quesadilla", "Chicken nuggets", "Veggie burger", "Hot dog", "Corn dog", "Scone", "Quiche Lorraine",
                 "Shrimp tempura", "Wonton soup", "Egg rolls", "Apple strudel", "Chicken teriyaki", "Battered cod", "Turkey gravy", "Chicken wrap",
                 "Breakfast cereal", "Granola", "Graham crackers", "Matzo ball soup", "Cupcake", "Cornbread", "Fruit tart", "Dinner roll"] {
      XCTAssertEqual(verdict(food, ["celiac"]).level, .notRecommended, food)
    }
    for food in ["Bunless burger", "Beef burger patty", "Burrito bowl", "Lettuce wrap", "Steak tartare", "Goat cheese", "Roasted carrots",
                 "Grilled chicken", "Curly kale"] {
      XCTAssertFalse(KeywordFlag.gluten.matches(food), food)
    }
  }

  func testAGoodFitForCeliacOrEoESaysOnlyTheNameWasChecked() {
    let rice = verdict("Brown rice", ["celiac"], Nutrients(kcal: 150, sodiumMg: 5, fiberG: 6))
    XCTAssertEqual(rice.level, .goodFit)
    XCTAssertEqual(rice.reasons.first?.text, "No gluten in the name, but check the label")
    XCTAssertEqual(verdict("Oatmeal", ["celiac"]).reasons.first?.text, "Oats only if the label says gluten-free")
    XCTAssertEqual(verdict("Brown rice", ["eoe"]).reasons.first?.text, "No common trigger in the name, but check the label")
    XCTAssertEqual(verdict("Brown rice", ["general"]).reasons, [])
  }

  func testEoEKnowsWheatByItsOtherNames() {
    for food in ["Pancakes", "Burrito", "Hamburger", "Doughnut"] { XCTAssertEqual(verdict(food, ["eoe"]).level, .moderation, food) }
    for food in ["Oatmeal", "Barley soup", "Rice cakes"] { XCTAssertEqual(verdict(food, ["eoe"]).level, .goodFit, food) }
  }

  func testPregnancy() {
    for food in ["Brie", "Feta salad"] {
      XCTAssertEqual(verdict(food, ["pregnancy"]).reasons.first?.text, "Soft cheese: only if the label says pasteurized", food)
    }
    for food in ["Cheddar", "Briefly cooked fish"] { XCTAssertEqual(verdict(food, ["pregnancy"]).level, .goodFit, food) }
    for food in ["Raw squid", "Crab, raw", "Duck breast, raw", "Bologna", "Queso fresco"] { XCTAssertEqual(verdict(food, ["pregnancy"]).level, .notRecommended, food) }
    XCTAssertEqual(verdict("Spaghetti bolognese", ["pregnancy"]).level, .goodFit)
  }

  func testAConditionsPageWarnsWhenItsAdviceIsWrongForThePerson() {
    for id in ["bodybuilding", "weight_loss", "liver"] {
      XCTAssertTrue(ConditionCatalog.warnings(for: id, profileConditions: ["ckd"]).contains { $0.contains("protein") }, id)
      XCTAssertEqual(ConditionCatalog.warnings(for: id, profileConditions: [id]), [], id)
    }
    XCTAssertEqual(ConditionCatalog.warnings(for: "high_cholesterol", profileConditions: ["celiac"]).count, 1)
    XCTAssertEqual(ConditionCatalog.warnings(for: "weight_loss", profileConditions: ["pregnancy"]).count, 1)
    XCTAssertEqual(ConditionCatalog.warnings(for: "weight_loss", profileConditions: [], isUnder18: true).count, 1)
    XCTAssertEqual(ConditionCatalog.warnings(for: "hypertension", profileConditions: ["ckd"]).count, 1)
    for c in ConditionCatalog.all { XCTAssertEqual(ConditionCatalog.warnings(for: c.id, profileConditions: [c.id]), [], c.id) }
  }

  func testUnderweightGetsNoDeficit() {
    let now = Date(timeIntervalSince1970: 1_798_848_000)
    let birth = Date(timeIntervalSince1970: 800_000_000)
    func allowed(_ kg: Double) -> Bool {
      TargetCalculator.allowsWeightLoss(stats: BodyStats(sex: .female, birthDate: birth, heightCm: 170, weightKg: kg, activity: .light), conditionIds: [], now: now)
    }
    XCTAssertFalse(allowed(50))  // BMI 17.3
    XCTAssertTrue(allowed(54))   // BMI 18.7
  }
}
