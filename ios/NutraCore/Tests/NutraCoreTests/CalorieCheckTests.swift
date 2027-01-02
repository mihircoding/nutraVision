import XCTest
@testable import NutraCore

/// Simulated people with a known energy use, so the estimate can be held against the truth.
final class CalorieCheckTests: XCTestCase {
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    private let now = Date(timeIntervalSince1970: 1_793_620_800)
    private let day = 86_400.0

    /// The same numbers every run (SplitMix64).
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func bell(_ sd: Double) -> Double {
            let u = Double.random(in: 1e-12..<1, using: &self), v = Double.random(in: 0..<1, using: &self)
            return sd * (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
        }
    }

    private struct Person {
        var uses = 2200.0
        var eats = 1800.0
        var target = 1800.0
        var planned = -0.36
        var goal: Double? = 70
        var startKg = 82.0
        var sex = Sex.female
        var birth = Date(timeIntervalSince1970: 300_000_000)
        var heightCm: Double? = 168
        var conditions: [String] = []
        var daySpread = 250.0
        var scaleNoise = 0.3
        var waterKg = 0.4
        /// A monthly rise in water weight, for a week.
        var cycleKg = 0.0
        var weighEvery = 2
        /// Chances a day isn't logged, or only half.
        var missed = 0.15
        var halfLogged = 0.1
        /// The share of the food that gets logged on a full day.
        var logs = 1.0
        var doctor = false
        var fluidLimit = false
        var exercise = 0.0
        var changedAt: Date?
    }

    private func input(_ p: Person, seed: UInt64 = 1, days: Int = 42) -> CalorieCheck.Input {
        var dice = Dice(state: seed)
        var kg = p.startKg, water = 0.0
        let phase = Double.random(in: 0..<28, using: &dice)
        var weighIns: [WeighIn] = [], logged: [LoggedDay] = []
        for ago in stride(from: days, to: 0, by: -1) {
            let start = calendar.date(byAdding: .day, value: -ago, to: calendar.startOfDay(for: now))!
            water = water * 0.8 + dice.bell(p.waterKg * 0.6)
            let cycle = (Double(ago) + phase).truncatingRemainder(dividingBy: 28) < 6 ? p.cycleKg : 0
            if p.weighEvery > 0, ago % p.weighEvery == 0 {
                weighIns.append(WeighIn(at: start.addingTimeInterval(7 * 3600), kg: kg + water + cycle + dice.bell(p.scaleNoise)))
            }
            let eaten = max(300, p.eats + dice.bell(p.daySpread))
            let luck = Double.random(in: 0..<1, using: &dice)
            if luck >= p.missed {
                let share = luck < p.missed + p.halfLogged ? 0.4 : 1
                logged.append(LoggedDay(day: start, foods: [Nutrients(kcal: eaten * p.logs * share)]))
            }
            kg += (eaten - p.uses) / 7700
        }
        let stats = BodyStats(sex: p.sex, birthDate: p.birth, heightCm: p.heightCm, weightKg: p.startKg, activity: .light)
        let plan = WeightPlanAnalysis.Input(weighIns: weighIns, goalKg: p.goal, plannedKgPerWeek: p.planned, stats: stats,
                                            conditions: p.conditions, days: logged, plan: IntakePlan(targets: .defaults, sex: p.sex))
        return .init(plan: plan, targetKcal: p.target, setByDoctor: p.doctor, hasFluidLimit: p.fluidLimit,
                     addedExerciseKcal: p.exercise, changedAt: p.changedAt)
    }

    private func check(_ p: Person, seed: UInt64 = 1, days: Int = 42) -> CalorieCheck {
        CalorieCheck(input(p, seed: seed, days: days), now: now, calendar: calendar)
    }

    /// No luck involved: every number is exact.
    private func exact(_ change: (inout Person) -> Void = { _ in }) -> Person {
        var p = Person(daySpread: 0, scaleNoise: 0, waterKg: 0, missed: 0, halfLogged: 0)
        change(&p)
        return p
    }

    private func advice(_ p: Person, line: UInt = #line) -> CalorieCheck.Advice? {
        let outcome = check(p).outcome
        guard case .estimate(_, let advice) = outcome else {
            XCTFail("\(outcome)", line: line)
            return nil
        }
        return advice
    }

    // MARK: The estimate

    func testTheTruthIsNearlyAlwaysInTheRange() {
        for (name, p) in [("plain", Person()),
                          ("salty", Person(daySpread: 400, scaleNoise: 0.5, waterKg: 0.8)),
                          ("cycle", Person(cycleKg: 1)),
                          ("weekly scale", Person(weighEvery: 7)),
                          ("gaps", Person(missed: 0.3, halfLogged: 0.15)),
                          ("steady", Person(eats: 2200, target: 2200, planned: 0, goal: nil))] {
            var inside = 0, estimates = 0, errors = 0.0
            for seed: UInt64 in 1...300 {
                guard case .estimate(let energy, _) = check(p, seed: seed).outcome else { continue }
                estimates += 1
                errors += energy.usedKcal - p.uses
                if abs(energy.usedKcal - p.uses) <= energy.marginKcal { inside += 1 }
            }
            XCTAssertGreaterThan(estimates, 100, name)
            XCTAssertGreaterThan(Double(inside) / Double(estimates), 0.85, name)
            XCTAssertLessThan(abs(errors) / Double(estimates), 60, name)
        }
    }

    func testHalfLoggedDaysDontCount() {
        // Left in, they would make it look as if this person needs 200 kcal less.
        var p = exact { $0.halfLogged = 0.2 }
        guard case .estimate(let energy, _) = check(p, seed: 3).outcome else { return XCTFail() }
        XCTAssertGreaterThan(energy.leftOutDays, 1)
        XCTAssertEqual(energy.intakeKcal, 1800)
        XCTAssertEqual(energy.usedKcal, 2200, accuracy: 15)
        p.halfLogged = 0.7
        p.missed = 0
        if case .estimate = check(p, seed: 3).outcome { XCTFail("a diary of half days is not an estimate") }
    }

    func testFoodThatIsNeverLogged() {
        // Half of it missing adds up to less than a body at rest uses.
        XCTAssertEqual(check(exact { $0.eats = 2600; $0.uses = 2600; $0.logs = 0.55 }).outcome, .notEnough([.implausible(tooLow: true)]))
        // A little missing can't be seen, and the target stays in the same, logged, calories.
        for seed: UInt64 in 1...200 {
            let p = Person(eats: 2100, target: 1700, logs: 0.85)
            if let kcal = check(p, seed: seed).suggestedKcal { XCTAssertGreaterThanOrEqual(kcal, 1600) }
        }
    }

    // MARK: Too little to go on

    private func missing(_ input: CalorieCheck.Input, line: UInt = #line) -> [CalorieCheck.Missing] {
        guard case .notEnough(let out) = CalorieCheck(input, now: now, calendar: calendar).outcome else {
            XCTFail("an estimate from too little", line: line)
            return []
        }
        XCTAssertTrue(out.allSatisfy { !$0.text.isEmpty })
        return out
    }

    func testSaysWhatIsMissing() {
        XCTAssertEqual(missing(input(exact { $0.weighEvery = 0 }, days: 10)), [.days(full: 10, leftOut: 0), .weighIns(0)])
        XCTAssertEqual(missing(input(exact { $0.weighEvery = 14 })), [.weighIns(2)])
        XCTAssertEqual(missing(input(exact(), days: 18)), [.longerSpan])
        var old = input(exact())
        old.plan.weighIns.removeAll { $0.at > now.addingTimeInterval(-10 * day) }
        XCTAssertEqual(missing(old), [.recentWeighIn])
        var few = input(exact())
        few.plan.days = few.plan.days.enumerated().filter { $0.offset % 3 == 0 }.map(\.element)
        XCTAssertEqual(missing(few), [.days(full: 9, leftOut: 0)])
        XCTAssertEqual(missing(input(exact { $0.weighEvery = 0 }, days: 0)), [.days(full: 0, leftOut: 0), .weighIns(0)])
        XCTAssertEqual(missing(input(Person(eats: 2200, daySpread: 900, scaleNoise: 1, missed: 0.3), seed: 5)), [.unclear])
    }

    // MARK: Not for everyone

    private func reasons(_ p: Person, line: UInt = #line) -> [CalorieCheck.Reason] {
        let result = check(p)
        XCTAssertFalse(result.isOffered, line: line)
        XCTAssertNil(result.suggestedKcal, line: line)
        XCTAssertNil(result.adviceText, line: line)
        guard case .notOffered(let reasons) = result.outcome else { return [] }
        XCTAssertTrue(reasons.allSatisfy { !$0.text(format: { "\($0) kg" }).isEmpty }, line: line)
        return reasons
    }

    func testNotOfferedWhereItCouldHarm() {
        XCTAssertEqual(reasons(exact { $0.doctor = true }), [.setByDoctor])
        for condition in ["heart_disease", "ckd", "liver"] {
            XCTAssertEqual(reasons(exact { $0.conditions = ["hypertension", condition] }), [.fluidConditions])
        }
        XCTAssertEqual(reasons(exact { $0.fluidLimit = true }), [.fluidConditions])
        XCTAssertEqual(reasons(exact { $0.conditions = ["pregnancy"] }), [.caution(.pregnancy)])
        // Under 18 even when nothing points to weight loss.
        let teen = now.addingTimeInterval(-16 * 365.25 * day)
        XCTAssertEqual(reasons(exact { $0.birth = teen; $0.planned = 0.25; $0.goal = 90; $0.eats = 2500 }), [.caution(.under18)])
        XCTAssertEqual(reasons(exact { $0.heightCm = nil }), [.profileIncomplete])
        XCTAssertEqual(reasons(exact { $0.startKg = 48; $0.goal = 55; $0.planned = 0.25; $0.eats = 2400 }), [.caution(.lowBodyWeight)])
        XCTAssertEqual(reasons(exact { $0.eats = 1100; $0.uses = 1500 }), [.caution(.lowIntake)])
        XCTAssertEqual(reasons(exact { $0.goal = 48 }), [.caution(.goalTooLow)])
        guard case .caution(.fastLoss)? = reasons(exact { $0.uses = 2750 }).first else { return XCTFail("fast loss") }
    }

    // MARK: The step

    func testSmallStepsTowardTheTruth() {
        // Uses 2200, so 1804 fits the plan of 0.36 kg a week.
        XCTAssertEqual(advice(exact()), .fits)
        XCTAssertEqual(advice(exact { $0.target = 1400 }), .change(toKcal: 1500))
        XCTAssertEqual(advice(exact { $0.target = 2200; $0.eats = 2200 }), .change(toKcal: 2100))
        XCTAssertEqual(advice(exact { $0.target = 2200 }), .paceAsPlanned, "the plan already works")
        XCTAssertEqual(advice(exact { $0.target = 1400; $0.exercise = 200 }), .fits, "exercise is added on top")
    }

    func testNeverUnderTheMinimumNorFasterThanAllowed() {
        let small = exact { $0.uses = 1560; $0.eats = 1560; $0.startKg = 60; $0.goal = 54; $0.planned = -0.6 }
        XCTAssertEqual(advice(with(small) { $0.target = 1290 }), .change(toKcal: 1200))
        XCTAssertEqual(advice(with(small) { $0.target = 1200; $0.planned = -1 }), .atMinimum)
        XCTAssertEqual(advice(with(small) { $0.target = 1000 }), .raiseToMinimum(kcal: 1200))
        XCTAssertEqual(CalorieCheck.paceKg(planned: -1, goalKg: 50, kg: 60), -0.6, accuracy: 0.001)
        XCTAssertEqual(CalorieCheck.paceKg(planned: -5, goalKg: nil, kg: 150), -1)
        XCTAssertEqual(CalorieCheck.paceKg(planned: -0.5, goalKg: 70, kg: 70.3), 0, "the goal is reached")
        XCTAssertEqual(CalorieCheck.paceKg(planned: -0.5, goalKg: 70, kg: 66), 0, "and passed")
        XCTAssertEqual(CalorieCheck.paceKg(planned: 0.25, goalKg: 84, kg: 84), 0)
        XCTAssertEqual(CalorieCheck.paceKg(planned: 0.25, goalKg: 84, kg: 79), 0.25)
    }

    func testOneStepAtATime() {
        let changed = now.addingTimeInterval(-5 * day)
        let p = exact { $0.target = 1400; $0.changedAt = changed }
        XCTAssertEqual(advice(p), .settling(until: calendar.date(byAdding: .day, value: 14, to: changed)!))
        XCTAssertEqual(advice(with(p) { $0.changedAt = changed.addingTimeInterval(-10 * day) }), .change(toKcal: 1500))
        // A phone whose clock was wrong must not block it for years.
        XCTAssertEqual(advice(with(p) { $0.changedAt = changed.addingTimeInterval(400 * day) }), .change(toKcal: 1500))
    }

    func testNoSuggestionIsEverUnsafe() {
        var suggestions = 0
        for seed: UInt64 in 1...1500 {
            var dice = Dice(state: seed &* 7919)
            let uses = Double.random(in: 1400...3200, using: &dice)
            let p = Person(uses: uses, eats: uses + Double.random(in: -900...500, using: &dice), target: Double.random(in: 1000...3000, using: &dice),
                           planned: Double.random(in: -1...1, using: &dice), goal: Double.random(in: 55...100, using: &dice),
                           startKg: Double.random(in: 55...120, using: &dice), sex: Sex.allCases[Int(seed % 3)],
                           logs: Double.random(in: 0.7...1, using: &dice))
            let result = check(p, seed: seed)
            guard let kcal = result.suggestedKcal else { continue }
            suggestions += 1
            XCTAssertTrue(result.analysis.cautions.isEmpty)
            XCTAssertGreaterThanOrEqual(kcal, TargetCalculator.minimumKcal(sex: p.sex))
            XCTAssertGreaterThanOrEqual(kcal, p.target - CalorieCheck.step)
            if p.target >= TargetCalculator.minimumKcal(sex: p.sex) { XCTAssertLessThanOrEqual(kcal, p.target + CalorieCheck.step) }
            if kcal < p.target, case .estimate(let energy, _) = result.outcome {
                let kg = result.analysis.trend.latest?.kg ?? 0
                XCTAssertGreaterThan(kcal, energy.usedKcal - min(1, kg / 100) * 1100 - 1, "a faster loss than allowed")
            }
        }
        XCTAssertGreaterThan(suggestions, 100)
    }

    /// Checks every two weeks and always accepts, over a year.
    func testAcceptingEveryTimeSettles() {
        var p = Person(uses: 2500, eats: 1600, target: 1600)
        var last = p.target
        for round: UInt64 in 1...26 {
            if let kcal = check(p, seed: round).suggestedKcal {
                XCTAssertLessThanOrEqual(abs(kcal - last), 100)
                p.target = kcal
                p.eats = kcal
                last = kcal
            }
        }
        XCTAssertGreaterThan(last, 1700)
        XCTAssertLessThan(last, 2500)
    }

    func testEveryAdviceHasWords() {
        XCTAssertTrue(check(exact { $0.target = 1400 }).adviceText?.contains("step up") == true)
        XCTAssertTrue(check(exact { $0.target = 2200; $0.eats = 2200 }).adviceText?.contains("uses") == false)
        XCTAssertTrue(check(exact()).adviceText?.contains("fits") == true)
    }

    private func with(_ p: Person, _ change: (inout Person) -> Void) -> Person {
        var p = p
        change(&p)
        return p
    }
}
