import XCTest
@testable import NutraCore

final class WidgetSnapshotTests: XCTestCase {
  private let owner = UUID()
  private var calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/New_York")!
    return c
  }()

  private func at(_ day: Int, _ hour: Int, _ minute: Int = 0, month: Int = 1) -> Date {
    calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute))!
  }

  private func snapshot(_ foods: [Nutrients], conditions: [String] = ["general"], limits: MineralLimits = .none,
                        exercise: Double = 0) -> WidgetSnapshot {
    WidgetSnapshot(owner: owner, day: at(2, 12), foods: foods, exerciseKcal: exercise,
                   plan: IntakePlan(targets: .defaults, mineralLimits: limits, conditions: conditions, sex: .female), calendar: calendar)
  }

  private func picked(_ conditions: [String], _ limits: MineralLimits = .none) -> [TrendNutrient] {
    snapshot([], conditions: conditions, limits: limits).lines.map(\.nutrient)
  }

  func testYesterdayNeverReadsAsToday() {
    let saved = snapshot([Nutrients(kcal: 1500)], exercise: 300)
    XCTAssertEqual(WidgetContent(saved, at: at(2, 23, 59), calendar: calendar),
                   .today(CaloriesToday(eaten: 1500, goal: 2300), saved.lines))
    XCTAssertEqual(WidgetContent(saved, at: at(3, 0), calendar: calendar), .newDay(goalKcal: 2000), "yesterday's exercise is gone too")
    XCTAssertEqual(WidgetContent(saved, at: at(1, 23), calendar: calendar), .newDay(goalKcal: 2000), "flew west, back into yesterday")
  }

  func testTheTimelineDrawsAgainAtMidnight() {
    XCTAssertEqual(WidgetContent.moments(from: at(2, 22), calendar: calendar), [at(2, 22), at(3, 0)])
    XCTAssertEqual(WidgetContent.moments(from: at(3, 0), calendar: calendar), [at(3, 0), at(4, 0)])
    // The clocks change on 14 March: that day has 23 hours.
    XCTAssertEqual(WidgetContent.moments(from: at(14, 0, month: 3), calendar: calendar).last, at(15, 0, month: 3))
    XCTAssertEqual(at(15, 0, month: 3).timeIntervalSince(at(14, 0, month: 3)), 23 * 3600)
  }

  func testStatesWithoutNumbers() {
    for (account, content) in [(WidgetSnapshot.Account.signedOut, WidgetContent.signedOut), (.doctor, .doctor), (.settingUp, .settingUp)] {
      let snapshot = WidgetSnapshot(account)
      XCTAssertNil(snapshot.owner)
      XCTAssertNil(snapshot.calories)
      XCTAssertEqual(WidgetContent(snapshot, at: at(2, 12), calendar: calendar), content)
      XCTAssertNotNil(content.message)
      XCTAssertFalse(content.canAdd)
    }
    XCTAssertEqual(WidgetContent(nil, at: at(2, 12), calendar: calendar), .unknown)
  }

  func testNutrientsThatMatter() {
    XCTAssertEqual(picked(["general"]), [.protein, .carbs, .fat])
    XCTAssertEqual(picked(["t2_diabetes"]), [.carbs, .fiber, .protein])
    XCTAssertEqual(picked(["t2_diabetes", "hypertension"]), [.carbs, .sodium, .fiber])
    XCTAssertEqual(picked(["ckd"]), [.sodium, .protein, .carbs])
    XCTAssertEqual(picked(["ckd"], MineralLimits(potassiumMg: 2000, phosphorusMg: 800)), [.potassium, .phosphorus, .sodium])
  }

  func testLines() {
    let ckd = snapshot([Nutrients(kcal: 105, sodiumMg: 2400, potassiumMg: 1200), Nutrients(kcal: 200)],
                       conditions: ["ckd"], limits: MineralLimits(potassiumMg: 2000))
    XCTAssertEqual(ckd.lines[0].amount, "1,200+ of 2,000 mg", "one food doesn't list potassium")
    XCTAssertEqual(ckd.lines[0].spoken, "Potassium, at least 1,200 of 2,000 mg")
    XCTAssertFalse(ckd.lines[0].isOver)
    XCTAssertTrue(ckd.lines[1].isOver)
    XCTAssertEqual(ckd.lines[1].amount, "2,400 of 2,300 mg")
    XCTAssertTrue(ckd.lines[2].isLimit, "protein, with kidney disease")
    XCTAssertFalse(snapshot([Nutrients(proteinG: 300)]).lines[0].isOver, "a goal can't be broken")
  }

  func testSurvivesSavingAndReading() throws {
    let saved = snapshot([Nutrients(kcal: 640.5, proteinG: 20)], conditions: ["ckd"], limits: MineralLimits(potassiumMg: 2000))
    let data = try JSONEncoder().encode(saved)
    XCTAssertEqual(try JSONDecoder().decode(WidgetSnapshot.self, from: data), saved)
    XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("ckd"), "the condition itself isn't stored")
  }

  func testCalories() {
    XCTAssertEqual(CaloriesToday(eaten: 1360, goal: 2000).spoken, "You have about 640 kcal left of today's 2,000.")
    XCTAssertEqual(CaloriesToday(eaten: 2120, goal: 2000).spoken, "You're about 120 kcal over today's goal of 2,000.")
    XCTAssertEqual(CaloriesToday(eaten: 0, goal: 2000).spoken, "Nothing is logged yet today. Your goal is 2,000 kcal.")
    XCTAssertEqual(CaloriesToday(eaten: 2000.4, goal: 2000).caption, "kcal left")
    XCTAssertEqual(CaloriesToday(eaten: 2120, goal: 2000).fraction, 1)
    XCTAssertEqual(CaloriesToday(eaten: 10, goal: 0).fraction, 0)
  }

  func testDrinks() {
    XCTAssertEqual(DrinkLogged.text(ml: 250, totalMl: 1250, limitMl: nil), "Logged 250 ml of water. That's 1,250 ml today.")
    XCTAssertEqual(DrinkLogged.text(ml: 250, totalMl: 1250, limitMl: 1500), "Logged 250 ml of water. That's 1,250 of your 1,500 ml limit today.")
    XCTAssertEqual(DrinkLogged.text(ml: 250, totalMl: 1750, limitMl: 1500),
                   "Logged 250 ml of water. That's 1,750 ml today, over your limit of 1,500 ml.")
    XCTAssertEqual(DrinkLogged.text(ml: 250, totalMl: nil, limitMl: 1500),
                   "Logged 250 ml of water. I couldn't check today's total against your limit.")
  }

  func testLinksOnlyOpenAScreen() {
    for link in AddLink.allCases { XCTAssertEqual(AddLink(link.url), link) }
    for bad in ["nutravision://add", "nutravision://add/", "nutravision://add/water", "nutravision://add/food?kcal=500",
                "nutravision://add/food#log", "nutravision://add/food/123", "nutravision://add/barcode/", "nutravision://x@add/food",
                "https://add/food", "nutravision://auth/reset", "nutravision://auth/reset?code=abc"] {
      XCTAssertNil(AddLink(URL(string: bad)!), bad)
    }
  }
}
