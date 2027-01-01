import XCTest
@testable import NutraCore

final class WeeklyReportTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }()
    private let monday = Date(timeIntervalSince1970: 1_793_577_600)  // 2 November 2026
    private let plan = IntakePlan(targets: .defaults, sex: .female)
    private let good = Nutrients(kcal: 2000, proteinG: 100, carbsG: 250, fatG: 67, satFatG: 20, sodiumMg: 2600, fiberG: 28)

    private func at(_ day: Int, hour: Double = 0) -> Date { monday.addingTimeInterval((Double(day) * 24 + hour) * 3600) }

    private func report(_ days: [(Int, Nutrients)], workouts: [WeeklyReport.Workout] = [], weighIns: [WeighIn] = [],
                        addsExercise: Bool = false, now: Date? = nil) -> WeeklyReport {
        WeeklyReport(week: .week(of: monday, calendar: calendar), days: days.map { LoggedDay(day: at($0.0), foods: [$0.1]) },
                     workouts: workouts, weighIns: weighIns, plan: plan, addsExercise: addsExercise,
                     now: now ?? at(20), calendar: calendar)
    }

    func testAveragesAndCounts() {
        var earlier = good
        earlier.kcal = 2200
        let r = report([(0, good), (1, good), (2, good), (-7, earlier), (-6, earlier), (-5, earlier)])
        XCTAssertEqual(r.loggedDays, 3)
        XCTAssertEqual(r.finishedDays, 7)
        XCTAssertEqual(r.rows.first?.average, 2000)
        XCTAssertEqual(r.rows.first?.change, -200)
        XCTAssertEqual(r.counts.map(\.nutrient), [.calories, .satFat, .sodium])
        XCTAssertEqual(r.counts.map(\.met), [3, 3, 0])
        XCTAssertEqual(r.best?.nutrient, .calories)
        XCTAssertEqual(r.hardest?.nutrient, .sodium)
    }

    func testTooLittleData() {
        let r = report([(0, good), (1, good)])
        XCTAssertFalse(r.hasEnoughFood)
        XCTAssertTrue(r.rows.isEmpty)
        XCTAssertTrue(r.counts.isEmpty)
        XCTAssertNil(r.best)
        XCTAssertNil(r.hardest)
    }

    func testTodayIsLeftOutAndAFewEarlierDaysAreNoComparison() {
        let r = report([(0, good), (1, good), (2, good), (3, Nutrients(kcal: 50)), (-1, good)], now: at(3, hour: 9))
        XCTAssertEqual(r.finishedDays, 3)
        XCTAssertEqual(r.rows.first?.average, 2000)
        XCTAssertNil(r.rows.first?.previous)
    }

    func testEatingVeryLittleIsNeverPraised() {
        let little = Nutrients(kcal: 700, proteinG: 100, carbsG: 50, fatG: 10, satFatG: 2, sodiumMg: 500, fiberG: 30)
        let r = report((0..<5).map { ($0, little) })
        XCTAssertTrue(r.intakeIsLow)
        XCTAssertNil(r.best)
        XCTAssertNil(r.hardest)
        // Nor do single days count as wins in an otherwise ordinary week.
        let mixed = report([(0, little), (1, good), (2, good), (3, good), (4, good)])
        XCTAssertFalse(mixed.intakeIsLow)
        XCTAssertEqual(mixed.hardest?.met, 0)
        XCTAssertEqual(mixed.hardest?.of, 4)
    }

    func testNothingStandsOutWhenEveryTargetIsMet() {
        var day = good
        day.sodiumMg = 2000
        XCTAssertNil(report((0..<4).map { ($0, day) }).hardest)
    }

    func testExerciseAndWeight() throws {
        let workouts = [at(1, hour: 17), at(3, hour: 17), at(-2, hour: 17)].map { WeeklyReport.Workout(at: $0, minutes: 40, kcal: 500) }
        let weights = [(-5, 80.0), (0, 79.0), (6, 80.0)].map { WeighIn(at: at($0.0, hour: 7), kg: $0.1) }
        var hungry = good
        hungry.kcal = 2500
        let r = report([(0, good), (1, hungry), (2, good)], workouts: workouts, weighIns: weights, addsExercise: true)
        XCTAssertEqual(r.exercise, .init(workouts: 2, minutes: 80, kcal: 1000))
        XCTAssertEqual(r.previousExercise.workouts, 1)
        XCTAssertEqual(r.counts.first?.met, 3, "the workout raised that day's goal")
        XCTAssertEqual(try XCTUnwrap(r.weightChangeKg), -0.5, accuracy: 0.001)
    }
}
