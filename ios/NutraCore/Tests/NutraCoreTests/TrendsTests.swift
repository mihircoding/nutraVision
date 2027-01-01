import XCTest
@testable import NutraCore

final class TrendsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        c.firstWeekday = 1
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }

    private func day(_ ago: Int, before today: Date, _ n: Nutrients) -> LoggedDay {
        LoggedDay(day: calendar.date(byAdding: .day, value: -ago, to: today)!, foods: [n])
    }

    func testFoodsAreGroupedByLocalDayAndEmptyDaysLeftOut() {
        let days = LoggedDay.group([
            (at: date(2026, 11, 3, 23), nutrients: Nutrients(kcal: 300)),  // already the 4th in UTC
            (at: date(2026, 11, 3, 8), nutrients: Nutrients(kcal: 200, potassiumMg: 100)),
            (at: date(2026, 11, 5, 8), nutrients: Nutrients(kcal: 0)),
        ], calendar: calendar)
        XCTAssertEqual(days.map(\.day), [date(2026, 11, 3)])
        XCTAssertEqual(days[0].total.kcal, 500)
        XCTAssertEqual(days[0].unlisted[.potassium], 1)
        XCTAssertEqual(days[0].unlisted[.phosphorus], 2)
    }

    func testWindowsLeaveTodayOutAndSurviveClockChanges() {
        let window = DayWindow.last(7, before: date(2026, 11, 4, 15), calendar: calendar)  // clocks change on 1 November
        XCTAssertEqual(window.start, date(2026, 10, 28))
        XCTAssertEqual(window.end, date(2026, 11, 4))
        XCTAssertEqual(window.days, 7)
        XCTAssertEqual(window.previous(calendar: calendar).start, date(2026, 10, 21))
        XCTAssertFalse(window.contains(date(2026, 11, 4)))
    }

    func testFinishedDaysOfAWeek() {
        let week = DayWindow.week(of: date(2026, 11, 4, 9), calendar: calendar)
        XCTAssertEqual(week.start, date(2026, 11, 1))
        XCTAssertEqual(week.days, 7)
        XCTAssertEqual(week.finished(by: date(2026, 11, 4, 9), calendar: calendar).days, 3)
        XCTAssertEqual(week.finished(by: date(2026, 11, 1, 9), calendar: calendar).days, 0)
        XCTAssertEqual(week.finished(by: date(2026, 12, 1), calendar: calendar).days, 7)
    }

    func testAverageCountsLoggedDaysOnly() {
        let now = date(2026, 11, 20, 12), today = date(2026, 11, 20)
        let window = DayWindow.last(7, before: now, calendar: calendar)
        var days = [1, 3, 5].map { day($0, before: today, Nutrients(kcal: 2000)) }
        days.append(day(0, before: today, Nutrients(kcal: 100)))  // today, not over
        let trend = NutrientTrend(.calories, days: days, window: window, calendar: calendar)
        XCTAssertEqual(trend.average, 2000)
        XCTAssertEqual(trend.loggedDays, 3)
        XCTAssertNil(trend.change)
        XCTAssertNil(NutrientTrend(.calories, days: [], window: window, calendar: calendar).average)
    }

    func testChangeNeedsEnoughDaysInBothPeriods() {
        let now = date(2026, 11, 20, 12), today = date(2026, 11, 20)
        let window = DayWindow.last(7, before: now, calendar: calendar)
        var days = [1, 2, 3].map { day($0, before: today, Nutrients(kcal: 1800)) }
        days += [8, 9].map { day($0, before: today, Nutrients(kcal: 2000)) }
        XCTAssertNil(NutrientTrend(.calories, days: days, window: window, calendar: calendar).change)
        days.append(day(14, before: today, Nutrients(kcal: 2000)))
        XCTAssertEqual(NutrientTrend(.calories, days: days, window: window, calendar: calendar).change, -200)
    }

    func testMineralsSkipDaysWithoutThem() {
        let now = date(2026, 11, 20, 12), today = date(2026, 11, 20)
        let window = DayWindow.last(7, before: now, calendar: calendar)
        let days = [day(1, before: today, Nutrients(kcal: 1800, potassiumMg: 1000)), day(2, before: today, Nutrients(kcal: 1800))]
        let trend = NutrientTrend(.potassium, days: days, window: window, calendar: calendar)
        XCTAssertEqual(trend.average, 1000)
        XCTAssertEqual(trend.loggedDays, 1)
        XCTAssertEqual(trend.unlistedFoods, 1)
    }

    func testSeriesLeavesGapsAndAveragesWeeksInLongWindows() {
        let now = date(2026, 11, 20, 12), today = date(2026, 11, 20)
        let days = [day(1, before: today, Nutrients(kcal: 1000)), day(3, before: today, Nutrients(kcal: 2000)),
                    day(90, before: today, Nutrients(kcal: 1500))]
        let week = TrendPoint.series(.calories, days: days, window: .last(7, before: now, calendar: calendar), calendar: calendar)
        XCTAssertEqual(week.map(\.value), [2000, 1000])
        let window = DayWindow.last(90, before: now, calendar: calendar)
        let quarter = TrendPoint.series(.calories, days: days, window: window, calendar: calendar)
        XCTAssertEqual(quarter.map(\.value), [1500, 1500])
        XCTAssertEqual(quarter.map(\.loggedDays), [1, 2])
        XCTAssertEqual(quarter.first?.start, window.start)
        XCTAssertEqual(quarter.last?.end, window.end)
    }

    func testMacroSplit() throws {
        let split = try XCTUnwrap(MacroSplit(proteinG: 100, carbsG: 200, fatG: 400 / 9))
        XCTAssertEqual(split.protein, 0.25, accuracy: 0.001)
        XCTAssertEqual(split.carbs, 0.5, accuracy: 0.001)
        XCTAssertEqual(split.fat, 0.25, accuracy: 0.001)
        XCTAssertNil(MacroSplit(days: []))
    }

    func testPlan() {
        var plan = IntakePlan(targets: .defaults, sex: .female)
        XCTAssertFalse(plan.nutrients.contains(.potassium))
        XCTAssertEqual(plan.aim(.protein), .atLeast)
        plan.mineralLimits.potassiumMg = 2000
        plan.conditions = ["ckd"]
        XCTAssertTrue(plan.nutrients.contains(.potassium))
        XCTAssertFalse(plan.nutrients.contains(.phosphorus))
        XCTAssertEqual(plan.aim(.protein), .limit)
        XCTAssertEqual(plan.isMet(.calories, by: Nutrients(kcal: 1900)), true)
        XCTAssertEqual(plan.isMet(.calories, by: Nutrients(kcal: 900)), false, "far under isn't within the goal")
        XCTAssertEqual(plan.isMet(.calories, by: Nutrients(kcal: 2500), exerciseKcal: 500), true)
        XCTAssertNil(plan.isMet(.potassium, by: Nutrients(kcal: 1900)))
        XCTAssertNil(plan.isMet(.sugar, by: Nutrients(kcal: 1900)))
    }

    func testMinimumCalories() {
        XCTAssertEqual(IntakePlan(targets: .defaults, sex: .male).minimumKcal, 1500)
        XCTAssertEqual(IntakePlan(targets: .defaults, sex: .female, doctorKcal: 1000).minimumKcal, 1000)
        XCTAssertEqual(IntakePlan(targets: .defaults, sex: .female, doctorKcal: 2500).minimumKcal, 1200)
    }

    func testHistoryDaysAndPages() {
        let times = [date(2026, 11, 3, 8), date(2026, 11, 5, 9), date(2026, 11, 3, 20)]
        let days = HistoryDay.group(times, calendar: calendar) { $0 }
        XCTAssertEqual(days.map(\.day), [date(2026, 11, 5), date(2026, 11, 3)])
        XCTAssertEqual(days[1].items, [times[2], times[0]])
        let page = DayWindow.page(endingOn: times[1], days: 14, calendar: calendar)
        XCTAssertEqual(page.end, date(2026, 11, 6))
        XCTAssertEqual(page.start, date(2026, 10, 23))
    }
}
