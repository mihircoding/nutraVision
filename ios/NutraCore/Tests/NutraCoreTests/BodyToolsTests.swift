import XCTest
@testable import NutraCore

final class BodyToolsTests: XCTestCase {
    private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }
    private func stats(born year: Int? = 1980, cm: Double? = 170, kg: Double? = 75) -> BodyStats {
        BodyStats(sex: .female, birthDate: year.map { utc.date(from: DateComponents(year: $0, month: 1, day: 1))! },
                  heightCm: cm, weightKg: kg, activity: .light)
    }
    private func block(_ tool: BodyTool, _ stats: BodyStats, _ conditions: [String] = ["general"],
                       _ cautions: [WeightPlanAnalysis.Caution] = []) -> BodyToolBlock? {
        BodyToolBlock.find(for: tool, stats: stats, conditions: conditions, cautions: cautions, now: at(10, 12))
    }

    // MARK: Who it's offered to

    func testNotOfferedWhereItCouldHarm() {
        XCTAssertNil(block(.fasting, stats()))
        for tool in [BodyTool.fasting, .progressPhotos] {
            XCTAssertEqual(block(tool, stats(), ["t2_diabetes", "pregnancy"]), .pregnancy)
            XCTAssertEqual(block(tool, stats(born: 2009)), .under18)
            XCTAssertEqual(block(tool, stats(kg: 50)), .underweight)
            XCTAssertEqual(block(tool, stats(), [], [.lowIntake]), .caution(.lowIntake))
        }
        XCTAssertEqual(block(.fasting, stats(), ["t1_diabetes"]), .type1Diabetes)
        XCTAssertNil(block(.progressPhotos, stats(), ["t1_diabetes"]))
    }

    func testUnknownAgeOrWeightIsNotTakenAsSafe() {
        XCTAssertEqual(block(.fasting, stats(born: nil)), .profileIncomplete)
        XCTAssertEqual(block(.fasting, stats(cm: nil)), .profileIncomplete)
        XCTAssertEqual(block(.fasting, stats(kg: nil)), .profileIncomplete)
        XCTAssertEqual(block(.fasting, stats(born: 2010, cm: nil)), .under18)
    }

    func testEighteenthBirthday() {
        let born = utc.date(from: DateComponents(year: 2008, month: 11, day: 10))!
        let person = BodyStats(sex: .male, birthDate: born, heightCm: 180, weightKg: 75, activity: .light)
        XCTAssertEqual(BodyToolBlock.find(for: .fasting, stats: person, conditions: [], now: at(9, 23)), .under18)
        XCTAssertNil(BodyToolBlock.find(for: .fasting, stats: person, conditions: [], now: at(10, 1)))
    }

    func testAskDoctorFirst() {
        XCTAssertEqual(FastingRules.askDoctor(["liver", "general", "ckd", "t2_diabetes"]), ["ckd", "liver", "t2_diabetes"])
        XCTAssertEqual(FastingRules.askDoctor(["hypertension"]), [])
    }

    // MARK: Fasting

    func testNothingLongerThanSixteenHours() {
        XCTAssertEqual(FastingPlan.allCases.map(\.hours), [12, 14, 16])
        XCTAssertEqual(FastingPlan.fourteen.title, "14:10")
    }

    func testEndsByItself() {
        let fast = FastingSpan(start: at(10, 20), plan: .twelve)
        XCTAssertTrue(fast.isRunning(at: at(11, 7, 59)))
        XCTAssertEqual(fast.progress(at: at(11, 2)), 0.5)
        XCTAssertFalse(fast.isRunning(at: at(11, 8)))
        XCTAssertEqual(fast.elapsed(at: at(12, 8)), 12 * 3600)
        XCTAssertEqual(fast.elapsed(at: at(10, 19)), 0)
        // A stop that arrives late doesn't make it longer.
        XCTAssertEqual(FastingSpan(start: at(10, 20), plan: .twelve, stoppedAt: at(11, 12)).end, at(11, 8))
    }

    func testStartRange() {
        let fast = FastingSpan(start: at(11, 6), plan: .twelve)
        XCTAssertEqual(fast.startRange(now: at(11, 8), previousEnd: nil), at(10, 20, 1)...at(11, 8))
        XCTAssertEqual(fast.startRange(now: at(11, 8), previousEnd: at(11, 1)), at(11, 1)...at(11, 8))
        XCTAssertEqual(fast.startRange(now: at(11, 8), previousEnd: at(11, 9)), at(11, 8)...at(11, 8))
    }

    func testFastsDontChainIntoADayWithoutFood() {
        let now = at(11, 12)
        let long = FastingSpan(start: at(10, 20), plan: .sixteen)  // until 12:00
        XCTAssertEqual(FastingRules.earliestStart(.sixteen, after: [long], now: now), at(11, 20))
        XCTAssertEqual(FastingRules.earliestStart(.twelve, after: [long], now: now), at(11, 20))
        // Stopped after two hours: 2 + 14 is 16.
        let short = FastingSpan(start: at(11, 10), plan: .twelve, stoppedAt: now)
        XCTAssertEqual(FastingRules.earliestStart(.fourteen, after: [short], now: now), now)
        XCTAssertEqual(FastingRules.earliestStart(.sixteen, after: [short], now: now), at(11, 20))
        XCTAssertEqual(FastingRules.earliestStart(.sixteen, after: [], now: now), now)
        // Yesterday's rhythm: 20:00 to 12:00, and 20:00 again.
        XCTAssertEqual(FastingRules.earliestStart(.sixteen, after: [long], now: at(11, 20)), at(11, 20))
    }

    func testFoodDuringAFast() {
        let fast = FastingSpan(start: at(10, 20), plan: .twelve)
        XCTAssertTrue(FastingRules.breaksFast(fast, foodAt: at(11, 1), kcal: 300))
        XCTAssertFalse(FastingRules.breaksFast(fast, foodAt: at(11, 1), kcal: 2))
        XCTAssertFalse(FastingRules.breaksFast(fast, foodAt: at(10, 19), kcal: 300))
        XCTAssertFalse(FastingRules.breaksFast(fast, foodAt: at(11, 9), kcal: 300))
    }

    func testDurations() {
        XCTAssertEqual(FastingSpan.text(14 * 3600), "14 h")
        XCTAssertEqual(FastingSpan.text(9 * 3600 + 20 * 60 + 59), "9 h 20 min")
        XCTAssertEqual(FastingSpan.text(299), "4 min")
    }

    // MARK: Water

    func testALimitIsNeverAGoal() {
        XCTAssertEqual(WaterAim(limitMl: 1500, goalMl: 2500, conditions: ["general"]), .limit(1500))
        for id in ["heart_disease", "ckd", "liver"] {
            XCTAssertEqual(WaterAim(limitMl: nil, goalMl: 2500, conditions: [id]), .askCareTeam)
            XCTAssertEqual(WaterAim(limitMl: 1200, goalMl: nil, conditions: [id]), .limit(1200))
        }
        XCTAssertEqual(WaterAim(limitMl: nil, goalMl: 2000, conditions: ["ibs"]), .goal(2000))
        XCTAssertEqual(WaterAim(limitMl: nil, goalMl: nil, conditions: []), .none)
    }

    func testSizes() {
        XCTAssertEqual(WaterSizes.cleaned([500, 250, 250, 0, 9999]), [250, 500])
        XCTAssertEqual(WaterSizes.cleaned([]), WaterSizes.standard)
        XCTAssertEqual(WaterSizes.cleaned(Array(100...120)).count, WaterSizes.most)
    }

    func testFluidOunces() {
        XCTAssertEqual(VolumeUnit.flOz.number(ml: 237), "8")
        XCTAssertEqual(VolumeUnit.flOz.ml(from: 8), 236.588, accuracy: 0.001)
        XCTAssertEqual(VolumeUnit.ml.format(ml: 1500), "1500 ml")
    }

    func testWeek() {
        let week = WaterWeek([(at(10, 8), 500), (at(10, 23, 59), 250), (at(9, 0), 1000), (at(3, 12), 900)], now: at(10, 15), calendar: utc)
        XCTAssertEqual(week.days.map(\.day).first, at(4, 0))
        XCTAssertEqual(week.days.map(\.ml), [0, 0, 0, 0, 0, 1000, 750])
        XCTAssertEqual(week.averageMl, 875)
        XCTAssertEqual(week.summary(.limit(800)), "Over your limit on 1 of 2 logged days")
        XCTAssertEqual(week.summary(.goal(700)), "Goal reached on 2 of 2 logged days")
        XCTAssertNil(week.summary(.askCareTeam))
        XCTAssertNil(WaterWeek([], now: at(10, 15), calendar: utc).averageMl)
    }

    func testWeekAcrossAClockChange() {
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = TimeZone(identifier: "America/Santiago")!  // 6 September 2026 starts at 01:00
        let now = santiago.date(from: DateComponents(year: 2026, month: 9, day: 8, hour: 9))!
        let days = WaterWeek([], now: now, calendar: santiago).days.map { santiago.component(.day, from: $0.day) }
        XCTAssertEqual(days, [2, 3, 4, 5, 6, 7, 8])
    }

    // MARK: Measurements

    func testMeasurementsAreStoredInCentimeters() {
        XCTAssertEqual(MeasurementKind.waist.parse("36", .inch)!, 91.44, accuracy: 0.001)
        XCTAssertEqual(MeasurementKind.waist.parse("92,5", .cm), 92.5)
        XCTAssertEqual(MeasurementKind.waist.format(91.44, .inch), "36.0 in")
        XCTAssertNil(MeasurementKind.waist.parse("3", .cm))
        XCTAssertNil(MeasurementKind.waist.parse("", .cm))
    }

    func testBodyFatIsAPercentInEveryUnit() {
        XCTAssertEqual(MeasurementKind.bodyFat.parse("28", .inch), 28)
        XCTAssertEqual(MeasurementKind.bodyFat.format(28, .inch), "28.0%")
        XCTAssertNil(MeasurementKind.bodyFat.parse("80", .cm))
    }
}
