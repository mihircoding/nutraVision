import XCTest
@testable import NutraCore

final class DailyCheckInTests: XCTestCase {
  private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
  }()
  private let midnight = Date(timeIntervalSince1970: 1_798_848_000)  // 2 January 2027
  private let targets = Targets(kcal: 2000, proteinG: 100, carbsG: 225, fatG: 67, satFatG: 22, sodiumMg: 1500, fiberG: 30)

  private func food(_ meal: Meal, kcal: Double = 600, protein: Double = 35, carbs: Double = 60, satFat: Double = 4, sodium: Double = 300,
                    fiber: Double = 9, potassium: Double? = nil) -> DailyCheckIn.Food {
    .init(meal: meal, nutrients: Nutrients(kcal: kcal, proteinG: protein, carbsG: carbs, fatG: 15, satFatG: satFat, sodiumMg: sodium,
                                           fiberG: fiber, potassiumMg: potassium))
  }

  private func day(_ back: Int, kcal: Double = 1950, sodium: Double = 1400) -> LoggedDay {
    LoggedDay(day: midnight.addingTimeInterval(-Double(back) * 86_400), foods: [Nutrients(kcal: kcal, satFatG: 25, sodiumMg: sodium)])
  }

  private func check(_ foods: [DailyCheckIn.Food], hour: Double, conditions: [String] = ["general"], limits: MineralLimits = .none,
                     split: MealSplit? = nil, week: [LoggedDay] = [], targets: Targets? = nil) -> DailyCheckIn {
    let targets = targets ?? self.targets
    return DailyCheckIn(.init(foods: foods, plan: IntakePlan(targets: targets, mineralLimits: limits, conditions: conditions, sex: .female),
                              goalKcal: targets.kcal, mealSplit: split, week: week, now: midnight.addingTimeInterval(hour * 3600),
                              calendar: calendar))
  }

  func testWhatIsLeftForDinner() {
    let c = check([food(.breakfast, sodium: 500), food(.lunch, sodium: 720)], hour: 16, conditions: ["hypertension"])
    XCTAssertEqual(c.topic, .nearLimit)
    XCTAssertEqual(c.text, "Keep dinner to about 250 mg of sodium to stay within today's limit of 1,500 mg.")
    XCTAssertEqual(c.nutrient, .sodium)
    for recipe in c.recipes {
      XCTAssertEqual(recipe.meal, .dinner)
      XCTAssertLessThanOrEqual(recipe.perServing.sodiumMg, 250)
      XCTAssertTrue(recipe.conditions.contains("hypertension"))
    }
    XCTAssertFalse(c.recipes.isEmpty)
  }

  func testSharedOverTheMealsToCome() {
    let c = check([food(.breakfast, sodium: 900)], hour: 10)
    XCTAssertEqual(c.text, "Keep lunch and dinner to about 300 mg of sodium each to stay within today's limit of 1,500 mg.")
  }

  func testHardlyAnythingLeftAndOver() {
    let near = check([food(.lunch, sodium: 1480)], hour: 16)
    XCTAssertEqual(near.topic, .nearLimit)
    XCTAssertTrue(near.text.hasPrefix("You're close to today's sodium limit (1,480 mg of 1,500 mg)"), near.text)
    let over = check([food(.lunch, sodium: 1700)], hour: 16)
    XCTAssertEqual(over.topic, .overLimit)
    XCTAssertTrue(over.text.hasPrefix("You're past today's sodium limit (1,700 mg of 1,500 mg)"), over.text)
    let late = check([food(.lunch, kcal: 900), food(.dinner, kcal: 900, sodium: 1700)], hour: 20)
    XCTAssertEqual(late.topic, .overLimit)
    XCTAssertTrue(late.text.hasSuffix("Tomorrow is a new day."))
    XCTAssertTrue(late.recipes.isEmpty)
  }

  func testPotassiumSaysWhenItIsNotListed() {
    let c = check([food(.breakfast, potassium: 900), food(.lunch, potassium: 700), food(.snack, kcal: 100, sodium: 20)], hour: 16, conditions: ["ckd"],
                  limits: MineralLimits(potassiumMg: 2000))
    XCTAssertEqual(c.nutrient, .potassium)
    XCTAssertEqual(c.note, "1 food today doesn't list potassium, so the real amount is higher.")
    for recipe in c.recipes { XCTAssertLessThanOrEqual(recipe.perServing.potassiumMg ?? .infinity, 400) }
  }

  func testDiabetesHearsAboutCarbs() {
    let morning = check([], hour: 8, conditions: ["t2_diabetes"], split: MealSplit())
    XCTAssertEqual(morning.text, "Your plan has about 56 g of carbs for breakfast.")
    let evening = check([food(.breakfast), food(.lunch)], hour: 17, conditions: ["t1_diabetes"])
    XCTAssertEqual(evening.text, "Today's goal has about 105 g of carbs left for dinner.")
    for recipe in morning.recipes + evening.recipes { XCTAssertTrue(recipe.conditions.contains("t2_diabetes") || recipe.conditions.contains("t1_diabetes")) }
    // Nothing that could make someone with a low skip carbs.
    XCTAssertNotEqual(check([food(.lunch, carbs: 300)], hour: 17, conditions: ["t1_diabetes"]).topic, .carbs)
  }

  func testLittleEatenIsNeverPraised() {
    XCTAssertEqual(check([food(.lunch, kcal: 300)], hour: 17).topic, .moreFood)
    XCTAssertEqual(check([food(.dinner, kcal: 400)], hour: 20).topic, .lowIntake)
    let low = (1...4).map { day($0, kcal: 700, sodium: 300) }
    XCTAssertEqual(check([food(.breakfast)], hour: 12, week: low).topic, .lowIntake)
    XCTAssertEqual(check([], hour: 8, conditions: ["t2_diabetes"], week: low).topic, .lowIntake)
    // Days without enough food don't count as days within a limit.
    let mixed = [day(1), day(2), day(3, kcal: 800, sodium: 200), day(4, kcal: 3000, sodium: 2500)]
    let c = check([food(.lunch, kcal: 800), food(.dinner, kcal: 800)], hour: 20, week: mixed)
    XCTAssertNotEqual(c.topic, .week, c.text)
  }

  func testNeverAsksAnyoneToEatLess() {
    let words = ["eat less", "cut back", "skip", "burn", "calories left", "too much"]
    for hour in stride(from: 0.5, to: 24, by: 1.5) {
      for kcal in [0.0, 200, 900, 2500, 5000] {
        for condition in ConditionCatalog.all.map(\.id) {
          for week in [[], (1...5).map { day($0, sodium: 2000) }, (1...5).map { day($0) }] {
            let foods = kcal > 0 ? [food(.breakfast, kcal: kcal, sodium: kcal / 2)] : []
            let c = check(foods, hour: hour, conditions: [condition], week: week)
            XCTAssertFalse(c.text.isEmpty)
            for word in words { XCTAssertFalse(c.text.lowercased().contains(word), c.text) }
            if c.nutrient == .calories { XCTAssertEqual(c.topic, .moreFood) }
            XCTAssertLessThanOrEqual(c.recipes.count, 2)
            XCTAssertTrue(c.recipes.allSatisfy { $0.conflicts(with: [condition]).isEmpty && $0.meal == c.meal })
          }
        }
      }
    }
  }

  func testFiberForDinnerButNotWithAnIrritatedGut() {
    let foods = [food(.breakfast), food(.lunch)]
    let c = check(foods, hour: 17)
    XCTAssertEqual(c.topic, .addMore)
    XCTAssertEqual(c.text, "A dinner with about 12 g of fiber would bring you to today's 30 g.")
    for id in ["ibs", "ibd"] { XCTAssertNotEqual(check(foods, hour: 17, conditions: [id]).nutrient, .fiber) }
  }

  func testStartOfTheDay() {
    let salty = check([], hour: 7, week: (1...5).map { day($0, sodium: $0 < 4 ? 2100 : 1200) }, targets: withRoom)
    XCTAssertEqual(salty.text, "Sodium went over your limit on 3 of the last 5 logged days, so breakfast is a good place to start low.")
    let fresh = check([], hour: 7)
    XCTAssertEqual(fresh.topic, .start)
    XCTAssertEqual(fresh.recipes.count, 2)
    XCTAssertEqual(check([], hour: 23).text, "Nothing is logged for today. You can still add what you ate.")
  }

  func testTheWeekAndAnOrdinaryDay() {
    let eaten = [food(.lunch, kcal: 900), food(.dinner, kcal: 900)]
    XCTAssertEqual(check(eaten, hour: 20, week: (1...4).map { day($0) }).text, "Sodium stayed within your limit on 4 of the last 4 logged days.")
    XCTAssertEqual(check(eaten, hour: 20).text,
                   "Going by what's logged, today is within your limits. The closest is sodium, at 600 mg of 1,500 mg.")
  }

  private var withRoom: Targets {
    var t = targets
    t.satFatG = 40
    return t
  }
}
