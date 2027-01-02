import XCTest
@testable import NutraCore

final class GoalSettingsTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_798_848_000)  // 2 January 2027, a Saturday
  private let utc: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
  }()

  private func owner(_ kcal: Double = 2200, doctor: Bool = false, conditions: [String] = ["general"], born: String = "1990-01-01",
                     kg: Double? = 75, goalKg: Double? = nil, rate: Double = 0) -> GoalOwner {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = .withFullDate
    return GoalOwner(targetKcal: kcal, setByDoctor: doctor,
                     stats: BodyStats(sex: .male, birthDate: formatter.date(from: born), heightCm: 178, weightKg: kg, activity: .moderate),
                     conditions: conditions, goalKg: goalKg, weeklyRateKg: rate)
  }

  private func average(_ goals: DayGoals) -> Double { (goals.byWeekday ?? [goals.average]).reduce(0, +) / Double(goals.byWeekday?.count ?? 1) }

  func testTheWeekAveragesTheTarget() throws {
    let higher = try XCTUnwrap(HigherDays(days: [2, 4, 6], extraKcal: 200))
    let goals = owner().goals(higher, now: now)
    XCTAssertEqual(goals.byWeekday, [2050, 2400, 2050, 2400, 2050, 2400, 2050])
    XCTAssertEqual(average(goals), 2200, accuracy: 0.001)
    XCTAssertEqual(goals.kcal(on: now, calendar: utc), 2050, "a Saturday")
    XCTAssertEqual(goals.kcal(on: now.addingTimeInterval(2 * 86_400), calendar: utc), 2400, "a Monday")
  }

  func testEveryChoiceKeepsTheAverageAndTheMinimum() throws {
    for target in stride(from: 1500.0, through: 4000, by: 125) {
      for count in 1...6 {
        for extra in [50.0, 300, 500] {
          let goals = owner(target).goals(try XCTUnwrap(HigherDays(days: Set(1...count), extraKcal: extra)), now: now)
          XCTAssertEqual(average(goals), target, accuracy: 0.001)
          let lowest = goals.byWeekday?.min() ?? target
          XCTAssertGreaterThanOrEqual(lowest, 1500 - 0.001)
          XCTAssertGreaterThanOrEqual(lowest, target * 0.8 - 0.001)
        }
      }
    }
  }

  func testADoctorsTargetStaysTheSameEveryDay() throws {
    let person = owner(doctor: true)
    XCTAssertEqual(person.block(now: now), .setByDoctor)
    XCTAssertEqual(person.goals(HigherDays(days: [2], extraKcal: 300), now: now), DayGoals(everyDay: 2200))
  }

  func testNotForThoseWithACaution() {
    let higher = HigherDays(days: [2], extraKcal: 300)
    for person in [owner(conditions: ["pregnancy"]), owner(born: "2011-01-01", rate: -0.5), owner(kg: 50), owner(goalKg: 50)] {
      guard case .cautions(let found) = person.block(now: now) else { return XCTFail("offered") }
      XCTAssertFalse(found.isEmpty)
      XCTAssertFalse(person.goals(higher, now: now).varies)
    }
    XCTAssertNil(owner().block(now: now))
  }

  func testNoRoomAboveTheMinimum() {
    for kcal in [1500.0, 1530, 1200] { XCTAssertEqual(owner(kcal).block(now: now), .noRoom) }
  }

  func testStoredChoicesComeBackAndBrokenOnesAreLeftOut() throws {
    let settings = GoalSettings(higherDays: HigherDays(days: [7, 1], extraKcal: 150),
                                mealSplit: MealSplit(carbs: try XCTUnwrap(MealShares(breakfast: 30, lunch: 30, dinner: 30, snack: 10))))
    XCTAssertEqual(try JSONDecoder().decode(GoalSettings.self, from: JSONEncoder().encode(settings)), settings)
    func decode(_ json: String) throws -> GoalSettings { try JSONDecoder().decode(GoalSettings.self, from: Data(json.utf8)) }
    XCTAssertEqual(try decode("{}"), GoalSettings())
    for broken in ["{\"days\":[],\"extra_kcal\":100}", "{\"days\":[1,2,3,4,5,6,7],\"extra_kcal\":100}", "{\"days\":[9],\"extra_kcal\":100}",
                   "{\"days\":[1],\"extra_kcal\":5000}", "\"x\"", "null"] {
      XCTAssertNil(try decode("{\"higher_days\":\(broken)}").higherDays, broken)
    }
    let uneven = "{\"breakfast\":50,\"lunch\":50,\"dinner\":50,\"snack\":0}"
    XCTAssertNil(try decode("{\"meal_split\":{\"kcal\":\(uneven),\"carbs\":\(uneven)}}").mealSplit)
  }

  func testMealGoalsAddUpToTheDay() {
    let split = MealSplit()
    let goals = Meal.allCases.map { split.goal(for: $0, dayKcal: 1937, dayCarbsG: 211) }
    XCTAssertEqual(goals.reduce(0) { $0 + $1.kcal }, 1937, accuracy: 0.001)
    XCTAssertEqual(goals.reduce(0) { $0 + $1.carbsG }, 211, accuracy: 0.001)
    XCTAssertNil(MealShares(breakfast: 120, lunch: -20, dinner: 0, snack: 0))
  }

  func testMacrosInPercent() {
    var t = Targets(kcal: 2000, proteinG: 100, carbsG: 250, fatG: 66.7, satFatG: 20, sodiumMg: 2300, fiberG: 28)
    XCTAssertEqual(t.percent(.protein), 20, accuracy: 0.01)
    XCTAssertEqual(t.percentTotal, 100, accuracy: 0.1)
    t.setPercent(.carbs, to: 40)
    XCTAssertEqual(t.carbsG, 200, accuracy: 0.001)
    XCTAssertEqual(t.percentTotal, 90, accuracy: 0.1)
    t.setKcalKeepingPercents(2400)
    XCTAssertEqual(t.proteinG, 120, accuracy: 0.001)
    XCTAssertEqual(t.sodiumMg, 2300)
    t.setPercent(.fat, to: .nan)
    XCTAssertEqual(t.fatG, 0)
    t.set(\.kcal, to: 0)
    XCTAssertEqual(t.percent(.protein), 0)
  }

  /// The widget knows the goal of a day the app hasn't seen yet.
  func testTheWidgetUsesEachWeekdaysGoal() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let sunday = Date(timeIntervalSince1970: 1_793_491_200 + 12 * 3600)  // 1 November 2026
    let goals = DayGoals(target: 2000, higher: HigherDays(days: [2], extraKcal: 300), minimumKcal: 1200)
    let snapshot = WidgetSnapshot(owner: UUID(), day: sunday, foods: [Nutrients(kcal: 500)], exerciseKcal: 100,
                                  plan: IntakePlan(targets: .defaults, sex: .female), goals: goals, calendar: calendar)
    XCTAssertEqual(snapshot.calories?.goal, goals.kcal(on: sunday, calendar: calendar) + 100)
    let saved = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
    let monday = sunday.addingTimeInterval(86_400)
    XCTAssertEqual(WidgetContent(saved, at: monday, calendar: calendar), .newDay(goalKcal: goals.kcal(on: monday, calendar: calendar)))
    XCTAssertGreaterThan(goals.kcal(on: monday, calendar: calendar), goals.kcal(on: sunday, calendar: calendar))
  }
}
