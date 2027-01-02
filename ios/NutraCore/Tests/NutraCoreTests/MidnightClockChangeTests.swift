import XCTest
@testable import NutraCore

/// In some places the clocks go forward at midnight, so a day starts at 01:00: Chile, Egypt, Lebanon, Cuba, Paraguay.
final class MidnightClockChangeTests: XCTestCase {
    /// Sunday 6 September 2026 starts at 01:00 in Santiago.
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Santiago")!
        c.firstWeekday = 1
        return c
    }()

    private func date(_ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: m, day: d, hour: h))!
    }

    private func start(_ m: Int, _ d: Int) -> Date { calendar.startOfDay(for: date(m, d)) }

    private func logged(_ days: [Date]) -> [LoggedDay] {
        LoggedDay.group(days.map { (at: $0, nutrients: Nutrients(kcal: 2000)) }, calendar: calendar)
    }

    func testTheDayStartsAtOne() {
        XCTAssertEqual(calendar.component(.hour, from: start(9, 6)), 1, "the test's own assumption")
    }

    func testAWindowFromThatDayHasAllItsDays() {
        let window = DayWindow.last(7, before: date(9, 13), calendar: calendar)
        XCTAssertEqual(window.start, start(9, 6))
        XCTAssertEqual(window.days, 7)
        let before = window.previous(calendar: calendar)
        XCTAssertEqual(before.start, start(8, 30))
        XCTAssertEqual(before.days, 7)
    }

    func testAWindowUpToThatDayStartsAtMidnight() {
        for count in [7, 30, 90] {
            let window = DayWindow.last(count, before: date(9, 6), calendar: calendar)
            XCTAssertEqual(window.end, start(9, 6))
            XCTAssertEqual(window.days, count)
            XCTAssertEqual(calendar.component(.hour, from: window.start), 0)
        }
    }

    func testTheWeekThatStartsThatDayHasSevenDays() {
        let week = DayWindow.week(of: date(9, 9), calendar: calendar)
        XCTAssertEqual(week.start, start(9, 6))
        XCTAssertEqual(week.days, 7)
        XCTAssertEqual(week.finished(by: date(9, 9), calendar: calendar).days, 3)
        XCTAssertEqual(week.previous(calendar: calendar).days, 7)
    }

    func testAPageOfHistoryStartsAtMidnight() {
        let page = DayWindow.page(endingOn: date(9, 5), days: 7, calendar: calendar)
        XCTAssertEqual(page.end, start(9, 6))
        XCTAssertEqual(page.start, start(8, 30))
    }

    func testNoDayIsLeftOutOfTheChart() {
        let days = logged((1...9).map { date(9, $0) })
        let window = DayWindow.last(9, before: date(9, 10), calendar: calendar)
        XCTAssertEqual(TrendPoint.series(.calories, days: days, window: window, calendar: calendar).map(\.start),
                       (1...9).map { start(9, $0) })
    }

    func testWeeklyBarsKeepEveryDay() {
        let window = DayWindow.last(90, before: date(10, 4), calendar: calendar)
        let days = logged((0..<90).map { calendar.date(byAdding: .day, value: $0, to: window.start.addingTimeInterval(12 * 3600))! })
        let points = TrendPoint.series(.calories, days: days, window: window, calendar: calendar)
        XCTAssertEqual(points.reduce(0) { $0 + $1.loggedDays }, 90)
        XCTAssertEqual(points.dropFirst().map(\.loggedDays), Array(repeating: 7, count: 12))
    }
}
