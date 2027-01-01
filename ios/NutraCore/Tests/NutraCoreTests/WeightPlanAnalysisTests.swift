import XCTest
@testable import NutraCore

final class WeightPlanAnalysisTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private let now = Date(timeIntervalSince1970: 1_793_620_800)
    private let day = 86_400.0

    private func kg(_ value: Double) -> String { String(format: "%.1f kg", value) }

    /// Weigh-ins every `step` days over `days`, ending at `end` and changing by `rate` a week.
    private func weighIns(end: Double, rate: Double, days: Int = 56, step: Int = 7, jitter: Double = 0.1) -> [WeighIn] {
        stride(from: 0, through: days, by: step).map { ago in
            let sign = (ago / step) % 2 == 0 ? 1.0 : -1.0
            return WeighIn(at: now.addingTimeInterval(-Double(ago) * day - 3600), kg: end - rate * Double(ago) / 7 + sign * jitter)
        }
    }

    private func input(_ weighIns: [WeighIn], goal: Double? = 74, planned: Double = -0.4, kcal: Double = 1500,
                       loggedDays: Int = 28, birth: TimeInterval = -50_000_000, heightCm: Double = 165,
                       conditions: [String] = []) -> WeightPlanAnalysis.Input {
        let days = (0..<loggedDays).map { i in
            LoggedDay(day: calendar.date(byAdding: .day, value: -(i + 1), to: calendar.startOfDay(for: now))!, foods: [Nutrients(kcal: kcal)])
        }
        let stats = BodyStats(sex: .female, birthDate: Date(timeIntervalSince1970: birth), heightCm: heightCm,
                              weightKg: 82, activity: .light)
        return .init(weighIns: weighIns, goalKg: goal, plannedKgPerWeek: planned, stats: stats, conditions: conditions,
                     days: days, plan: IntakePlan(targets: .defaults, conditions: conditions, sex: .female))
    }

    private func analyze(_ input: WeightPlanAnalysis.Input) -> WeightPlanAnalysis {
        WeightPlanAnalysis(input, now: now, calendar: calendar)
    }

    // MARK: Trend

    func testTrendFollowsASteadyChangeWithoutLag() throws {
        let trend = WeightTrend(weighIns(end: 82, rate: -0.5, step: 1, jitter: 0.5), now: now, calendar: calendar)
        XCTAssertEqual(try XCTUnwrap(trend.latest).kg, 82, accuracy: 0.2)
        XCTAssertEqual(try XCTUnwrap(trend.pace).kgPerWeek, -0.5, accuracy: 0.05)
    }

    func testTrendOfOneAndOfTwoWeighInsADay() {
        let one = WeightTrend([WeighIn(at: now, kg: 80)], now: now, calendar: calendar)
        XCTAssertEqual(one.points.map(\.kg), [80])
        XCTAssertNil(one.pace)
        let two = WeightTrend([WeighIn(at: now, kg: 81), WeighIn(at: now.addingTimeInterval(-3600), kg: 80)], now: now, calendar: calendar)
        XCTAssertEqual(two.points.map(\.kg), [80.5])
        XCTAssertNil(WeightTrend([], now: now, calendar: calendar).latest)
    }

    func testPaceNeedsTwoRecentWeeks() {
        XCTAssertNil(WeightTrend(weighIns(end: 82, rate: -0.5, days: 10, step: 1), now: now, calendar: calendar).pace)
        let old = weighIns(end: 82, rate: -0.5).map { WeighIn(at: $0.at.addingTimeInterval(-20 * day), kg: $0.kg) }
        XCTAssertNil(WeightTrend(old, now: now, calendar: calendar).pace)
    }

    // MARK: Projection

    func testProjectionIsARangeAroundThePace() throws {
        let result = analyze(input(weighIns(end: 82, rate: -0.4)))
        XCTAssertTrue(result.cautions.isEmpty)
        guard case .between(let early, let late) = result.projection else { return XCTFail("\(result.projection)") }
        let weeks = [early, late].map { $0.timeIntervalSince(now) / (7 * day) }
        XCTAssertLessThan(weeks[0], 20)
        XCTAssertGreaterThan(weeks[1], 20)
        XCTAssertLessThan(weeks[1], 40)
    }

    func testNoDateWithoutAGoodReason() {
        XCTAssertEqual(analyze(input(weighIns(end: 82, rate: 0.4))).projection, .wrongWay)
        XCTAssertEqual(analyze(input(weighIns(end: 82, rate: 0.02))).projection, .level)
        XCTAssertEqual(analyze(input(weighIns(end: 82, rate: -0.4, days: 7))).projection, .tooLittleData)
        XCTAssertEqual(analyze(input([])).projection, .tooLittleData)
        XCTAssertEqual(analyze(input(weighIns(end: 82, rate: -0.4), goal: nil)).projection, .noGoal)
        XCTAssertEqual(analyze(input(weighIns(end: 74.2, rate: -0.4))).projection, .atGoal)
        XCTAssertEqual(analyze(input(weighIns(end: 110, rate: -0.15, step: 1))).projection, .tooFar)
    }

    // MARK: Energy

    func testEnergyComesFromIntakeAndTrend() throws {
        let energy = try XCTUnwrap(analyze(input(weighIns(end: 82, rate: -0.4, jitter: 0))).energy)
        XCTAssertEqual(energy.intakeKcal, 1500)
        XCTAssertEqual(energy.balanceKcal, -440, accuracy: 1)
        XCTAssertEqual(energy.usedKcal, 1940, accuracy: 1)
        XCTAssertNil(analyze(input(weighIns(end: 82, rate: -0.4), loggedDays: 10)).energy)
    }

    // MARK: Safety

    private func assertWithheld(_ input: WeightPlanAnalysis.Input, _ caution: WeightPlanAnalysis.Caution, line: UInt = #line) {
        let result = analyze(input)
        XCTAssertTrue(result.cautions.contains(caution), "\(result.cautions)", line: line)
        XCTAssertFalse(result.showsPlan, line: line)
        XCTAssertEqual(result.projection, .withheld, line: line)
        XCTAssertNil(result.energy, line: line)
        XCTAssertEqual(result.explanation(plannedKgPerWeek: -0.4, format: kg).count, 1, "no talk of the plan", line: line)
    }

    func testWeightLossIsNotEncouragedWhenItCouldHarm() {
        let steady = weighIns(end: 82, rate: -0.4)
        assertWithheld(input(steady, conditions: ["pregnancy"]), .pregnancy)
        assertWithheld(input(steady, birth: now.timeIntervalSince1970 - 16 * 365.25 * day), .under18)
        assertWithheld(input(steady, goal: 49), .goalTooLow)
        assertWithheld(input(weighIns(end: 49, rate: -0.1), goal: nil), .lowBodyWeight)
        assertWithheld(input(steady, kcal: 900), .lowIntake)
    }

    func testFastLoss() {
        let result = analyze(input(weighIns(end: 82, rate: -0.95, jitter: 0)))
        XCTAssertEqual(result.projection, .withheld)
        guard case .fastLoss(let percent)? = result.cautions.first else { return XCTFail("\(result.cautions)") }
        XCTAssertEqual(percent, 1.16, accuracy: 0.01)
        guard case .rapidLoss? = analyze(input(weighIns(end: 82, rate: -2))).cautions.first else { return XCTFail() }
    }

    func testFluidGainWithholdsAGainPlan() {
        var list = weighIns(end: 80, rate: 0.25)
        list.append(WeighIn(at: now, kg: 83))
        let result = analyze(input(list, goal: 85, planned: 0.25, conditions: ["heart_disease"]))
        guard case .fluid? = result.cautions.first else { return XCTFail("\(result.cautions)") }
        XCTAssertEqual(result.projection, .withheld)
    }

    func testAnUnderweightPersonMayPlanToGain() {
        let result = analyze(input(weighIns(end: 49, rate: 0.25), goal: 55, planned: 0.25))
        XCTAssertTrue(result.cautions.isEmpty, "\(result.cautions)")
        guard case .between = result.projection else { return XCTFail("\(result.projection)") }
    }

    // MARK: Words

    func testExplanationComparesWithThePlan() {
        func last(_ rate: Double, planned: Double) -> String {
            analyze(input(weighIns(end: 82, rate: rate, step: 1), planned: planned)).explanation(plannedKgPerWeek: planned, format: kg).last ?? ""
        }
        XCTAssertTrue(last(-0.4, planned: -0.4).contains("close to the plan"))
        XCTAssertTrue(last(-0.1, planned: -0.5).contains("slower than planned"))
        XCTAssertTrue(last(-0.7, planned: -0.25).contains("faster than planned"))
        XCTAssertTrue(last(0.4, planned: -0.5).contains("other way"))
        XCTAssertTrue(last(0, planned: 0).contains("holding steady"))
        XCTAssertTrue(last(0.3, planned: 0).contains("up by about 0.3 kg a week"))
    }
}
