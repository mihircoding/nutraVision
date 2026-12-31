import XCTest
@testable import NutraCore

final class GoalForecastTests: XCTestCase {
    func testWeeksToGoal() {
        XCTAssertEqual(GoalForecast(weightKg: 82, goalKg: 77, weeklyRateKg: -0.5), .weeks(10))
        XCTAssertEqual(GoalForecast(weightKg: 60, goalKg: 63, weeklyRateKg: 0.25), .weeks(12))
        XCTAssertEqual(GoalForecast(weightKg: 82, goalKg: 81.3, weeklyRateKg: -1), .weeks(1))
        XCTAssertEqual(GoalForecast(weightKg: 82, goalKg: 1e30, weeklyRateKg: 0.25), .weeks(5_200))  // must not crash
    }

    func testPacesThatNeverGetThere() {
        XCTAssertEqual(GoalForecast(weightKg: 82, goalKg: 77, weeklyRateKg: 0), .holding)
        XCTAssertEqual(GoalForecast(weightKg: 82, goalKg: 77, weeklyRateKg: 0.5), .wrongWay)
        XCTAssertEqual(GoalForecast(weightKg: 60, goalKg: 65, weeklyRateKg: -0.25), .wrongWay)
        XCTAssertEqual(GoalForecast(weightKg: 82, goalKg: 82.2, weeklyRateKg: -0.5), .atGoal)
    }
}
