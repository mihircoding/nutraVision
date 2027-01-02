import XCTest
@testable import NutraCore

/// The reports judge each day by its own goal.
final class DayGoalUseTests: XCTestCase {
  private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    c.firstWeekday = 2
    return c
  }()
  private let monday = Date(timeIntervalSince1970: 1_793_577_600)  // 2 November 2026

  func testTheWeeklyReportUsesEachWeekdaysGoal() throws {
    var plan = IntakePlan(targets: .defaults, sex: .female)
    let eaten = [2400.0, 1760, 1760, 1760]
    let days = eaten.enumerated().map {
      LoggedDay(day: monday.addingTimeInterval(Double($0.offset) * 86_400), foods: [Nutrients(kcal: $0.element, sodiumMg: 100)])
    }
    func met() -> Int? {
      WeeklyReport(week: .week(of: monday, calendar: calendar), days: days, workouts: [], weighIns: [], plan: plan, addsExercise: false,
                   now: monday.addingTimeInterval(20 * 86_400), calendar: calendar).counts.first?.met
    }
    XCTAssertEqual(met(), 0)
    plan.dayGoals = DayGoals(target: 2000, higher: HigherDays(days: [2], extraKcal: 450), minimumKcal: 1200)
    XCTAssertEqual(met(), 4)
  }

  func testDoctorsFlagsUseEachDaysGoal() {
    let days = [Nutrients(kcal: 2300), Nutrients(kcal: 2300)]
    XCTAssertEqual(PatientFlags.flags(days: days, targets: .defaults, dailyGoalKcal: 2000).map(\.text), ["Calories over goal on 2 of 2 logged days"])
    XCTAssertEqual(PatientFlags.flags(days: days, targets: .defaults, dailyGoalKcal: 2000, goals: [2400, 1900]).map(\.text),
                   ["Calories over goal on 1 of 2 logged days"])
    var input = VisitSummary.Input(days: 30, targets: .defaults)
    input.foodDays = days
    input.foodGoals = [2400, 2200]
    let food = VisitSummary.sections(input, formatGlucose: { "\($0)" }, formatWeight: { "\($0)" })
    XCTAssertFalse(food.contains { $0.title == "To discuss" })
    XCTAssertEqual(food.first { $0.title == "Food" }?.lines[1], "Calories: 2,300 kcal (average goal 2,300)")
  }
}
