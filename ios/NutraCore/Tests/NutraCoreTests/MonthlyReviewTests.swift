import XCTest
@testable import NutraCore

final class MonthlyReviewTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private let now = ISO8601DateFormatter().date(from: "2027-01-02T12:00:00Z")!
    private var month: DayWindow { MonthlyReview.month(before: now, calendar: calendar) }

    private func at(_ day: Int) -> Date { calendar.date(byAdding: .day, value: day, to: month.start)! }

    private func food(_ range: Range<Int>, kcal: Double = 1900, sodium: Double = 2000, fiber: Double = 30) -> [LoggedDay] {
        range.map { LoggedDay(day: at($0), foods: [Nutrients(kcal: kcal, proteinG: 90, carbsG: 200, fatG: 60, satFatG: 15, sodiumMg: sodium, fiberG: fiber)]) }
    }

    private func input(_ days: [LoggedDay], conditions: [String] = [], check: Bool = true, goal: Double? = nil) -> MonthlyReview.Input {
        var targets = Targets.defaults
        targets.kcal = 1900
        let plan = IntakePlan(targets: targets, conditions: conditions, sex: .female)
        let weighIns = stride(from: -30, to: 32, by: 3).map { WeighIn(at: at($0), kg: 80 - Double($0) * 0.02) }
        let stats = BodyStats(sex: .female, birthDate: Date(timeIntervalSince1970: 0), heightCm: 165, weightKg: 80, activity: .light)
        let result = CalorieCheck(.init(plan: .init(weighIns: weighIns, goalKg: goal, plannedKgPerWeek: 0, stats: stats, conditions: conditions,
                                                    days: days, plan: plan), targetKcal: 1900, setByDoctor: false), now: now, calendar: calendar)
        return .init(month: month, days: days, workouts: [.init(at: at(3), minutes: 40, kcal: 200), .init(at: at(-3), minutes: 30, kcal: 200)],
                     weighIns: weighIns, plan: plan, addsExercise: false, check: check ? result : nil)
    }

    private func review(_ input: MonthlyReview.Input) -> MonthlyReview {
        MonthlyReview(input, now: now, calendar: calendar, formatGlucose: { "\(Int($0)) mg/dL" }, formatWeight: { String(format: "%.1f kg", $0) })
    }

    private func lines(_ title: String, _ review: MonthlyReview) -> [String] { review.sections.first { $0.title == title }?.lines ?? [] }

    func testItIsTheLastFinishedMonth() {
        XCTAssertEqual(DayKey.key(for: month.start, calendar: calendar), "2026-12-01")
        XCTAssertEqual(month.days, 31)
        // 31 March minus a month is February, whatever its length.
        let march = ISO8601DateFormatter().date(from: "2027-03-31T12:00:00Z")!
        XCTAssertEqual(MonthlyReview.month(before: march, calendar: calendar).days, 28)
    }

    func testWhatChanged() {
        let result = review(input(food(-31..<0) + food(0..<20, sodium: 2400)))
        let text = lines("Food", result)
        XCTAssertEqual(text.first, "Logged on 20 days. Before: 31 days.")
        XCTAssertTrue(text.contains("Sodium: about \(2400.formatted()) mg a day, 400 mg more than before"), "\(text)")
        XCTAssertTrue(text.contains { $0.hasPrefix("About the same as before: calories") }, "\(text)")
        XCTAssertTrue(text.contains("Sodium within the limit on 0 of 20 days"), "\(text)")
        XCTAssertEqual(lines("Exercise", result), ["1 workout, 40 minutes. Before: 1 workout, 30 minutes."])
        XCTAssertTrue(lines("Weight", result)[0].contains("less than before"))
        XCTAssertEqual(lines("Readings", result), ["None logged"])
    }

    func testTooLittleToCompare() {
        let text = lines("Food", review(input(food(0..<4))))
        XCTAssertEqual(text, ["Logged on 4 days. Before: none.", "Averages need at least 7 logged days."])
        XCTAssertFalse(lines("Food", review(input(food(0..<10) + food(-3..<0)))).contains { $0.contains("than before") })
    }

    func testReadingsNextToTheOnesBefore() {
        var i = input(food(0..<20))
        i.bloodPressure = [(at(2), 130, 80), (at(4), 140, 90), (at(-5), 150, 95)]
        i.glucose = [(at(2), 110)]
        XCTAssertEqual(lines("Readings", review(i)),
                       ["Blood pressure: Average 135/85 over 2 readings", "Before: Average 150/95 over 1 reading",
                        "Blood sugar: 100% from 70 mg/dL to 180 mg/dL (1 of 1 reading)"])
    }

    func testAtMostThreeSuggestions() {
        var i = input(food(0..<15, sodium: 4000), conditions: ["hypertension"])
        i.symptoms = [at(1), at(2), at(3), at(3)]
        XCTAssertEqual(review(i).suggestions.map(\.place), [.recipes, .vitals, .visitSummary])
        XCTAssertEqual(review(input(food(0..<31))).suggestions.map(\.place), [.calorieCheck])
        XCTAssertEqual(review(input(food(0..<9))).suggestions.map(\.place), [.reminders])
    }

    func testALowIntakeIsNotASuccess() {
        let result = review(input(food(-31..<0) + food(0..<31, kcal: 900, sodium: 500)))
        XCTAssertEqual(lines("Food", result), ["Logged on 31 days. Before: 31 days.", IntakePlan.lowIntakeNote(forDoctor: false)])
        XCTAssertEqual(result.suggestions.map(\.place), [.visitSummary])
        XCTAssertFalse(lines("Weight", result)[0].contains("less"))
    }

    func testNoCalorieOrWeightTalkInPregnancy() {
        let result = review(input(food(-31..<0, kcal: 2400) + food(0..<31), conditions: ["pregnancy"]))
        XCTAssertFalse(lines("Food", result).contains { $0.lowercased().contains("calories") })
        XCTAssertFalse(lines("Weight", result)[0].contains("less"))
        XCTAssertFalse(result.suggestions.contains { $0.place == .calorieCheck })
    }

    func testAnOldMonthHasNoIdeasAndAnEmptyOneSaysSo() {
        XCTAssertTrue(review(input(food(0..<20, sodium: 4000), check: false)).suggestions.isEmpty)
        var i = input([])
        i.weighIns = []
        i.workouts = []
        XCTAssertTrue(review(i).isEmpty)
        XCTAssertTrue(review(i).suggestions.isEmpty)
    }

    func testText() {
        let text = review(input(food(0..<20))).text(title: "Monthly review", period: "December 2026", note: "Not medical advice.")
        XCTAssertTrue(text.hasPrefix("Monthly review\nDecember 2026\n\nFood\n- Logged on 20 days."))
        XCTAssertTrue(text.hasSuffix("Not medical advice."))
    }
}
