import XCTest
@testable import NutraCore

final class MilestonesTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    private let start = Date(timeIntervalSince1970: 1_793_620_800)

    private func day(_ n: Int, hour: Double = 0) -> Date {
        calendar.date(byAdding: .day, value: n, to: start)!.addingTimeInterval(hour * 3600)
    }

    private func all(food: [Int] = [], recipes: [(Int, String)] = [], readings: [Int] = [], low: Bool = false, now: Int = 400) -> [Milestone] {
        Milestone.all(food: food.map { day($0) }, recipes: recipes.map { (at: day($0.0), id: $0.1) }, readings: readings.map { day($0) },
                      intakeIsLow: low, now: day(now), calendar: calendar)
    }

    private func find(_ id: String, _ list: [Milestone]) -> Milestone { list.first { $0.id == id }! }

    func testAWeekNeedsNoRow() {
        let list = all(food: [0, 0, 3, 5, 9, 20, 21, 40])
        XCTAssertEqual(find("foodDays-7", list).reachedOn, calendar.startOfDay(for: day(40)))
        XCTAssertEqual(find("foodDays-1", list).reachedOn, calendar.startOfDay(for: day(0)))
        XCTAssertEqual(find("foodDays-30", list).count, 7)
        XCTAssertNil(find("foodDays-30", list).reachedOn)
    }

    func testRecipesCountOnce() {
        let list = all(recipes: [(1, "a"), (2, "a"), (0, "b")] + (3..<11).map { ($0, "r\($0)") })
        XCTAssertEqual(find("recipes-10", list).reachedOn, day(10))
        XCTAssertEqual(find("recipes-25", list).count, 10)
    }

    func testAMissedDayTakesNothingAway() {
        let run = Array(10..<17)
        let reached = find("readingsInARow-7", all(readings: run))
        XCTAssertEqual(reached.reachedOn, calendar.startOfDay(for: day(16)))
        XCTAssertEqual(find("readingsInARow-7", all(readings: run + [30, 50])), reached)
        // Before it is reached too: the best run stays.
        XCTAssertEqual(find("readingsInARow-7", all(readings: [1, 2, 3, 4, 5, 8])).count, 5)
        XCTAssertEqual(find("readingsInARow-7", all(readings: [1, 2, 3, 4, 5, 8, 9, 20])).count, 5)
        // More data never makes any count smaller.
        for n in 0..<40 {
            let before = all(food: Array(0..<n), readings: Array(0..<n)), after = all(food: Array(0..<n) + [n + 3], readings: Array(0..<n) + [n + 3])
            for (a, b) in zip(before, after) { XCTAssertLessThanOrEqual(a.count, b.count) }
        }
    }

    func testARunAcrossAClockChange() {
        // 1 November 2026: the clocks go back in New York.
        XCTAssertNotNil(find("readingsInARow-7", all(readings: Array(-7..<1))).reachedOn)
    }

    func testPlannedMealsDontCount() {
        XCTAssertEqual(find("foodDays-1", all(food: [5], now: 4)).count, 0)
        XCTAssertEqual(find("recipes-1", all(recipes: [(5, "a")], now: 4)).count, 0)
    }

    func testNothingAboutFoodWhenLittleIsEaten() {
        let list = all(food: Array(0..<30), readings: [1], low: true)
        XCTAssertFalse(list.contains { $0.kind == .foodDays })
        XCTAssertEqual(find("readingDays-1", list).count, 1)
    }

    func testWordsAreAboutHabits() {
        for m in all() {
            let text = (m.title + m.detail).lowercased()
            for word in ["weight", "calorie", "less", "streak", "lost", "goal"] { XCTAssertFalse(text.contains(word), "\(m.id): \(word)") }
        }
    }
}
