import Foundation

/// How the weight really moves against the plan, and what may not be said about it: no date, planned pace or calorie
/// gap to anyone for whom losing weight could be harmful.
public struct WeightPlanAnalysis: Equatable, Sendable {
    public struct Input: Sendable {
        public var weighIns: [WeighIn]
        public var goalKg: Double?
        /// What the calorie target aims for; negative to lose.
        public var plannedKgPerWeek: Double
        public var stats: BodyStats
        public var conditions: [String]
        /// Logged days, the last `WeightTrend.paceDays` at least.
        public var days: [LoggedDay]
        public var plan: IntakePlan

        public init(weighIns: [WeighIn], goalKg: Double?, plannedKgPerWeek: Double, stats: BodyStats,
                    conditions: [String], days: [LoggedDay], plan: IntakePlan) {
            self.weighIns = weighIns
            self.goalKg = goalKg
            self.plannedKgPerWeek = plannedKgPerWeek
            self.stats = stats
            self.conditions = conditions
            self.days = days
            self.plan = plan
        }
    }

    /// A reason to talk to a doctor instead of looking at the plan.
    public enum Caution: Equatable, Sendable {
        case pregnancy, under18, goalTooLow, lowBodyWeight, lowIntake
        /// Percent of body weight a week.
        case fastLoss(percent: Double)
        case rapidLoss(RapidWeightLoss)
        case fluid(RapidWeightGain)
    }

    public enum Projection: Equatable, Sendable {
        /// Left out on purpose: see `cautions`.
        case withheld
        case noGoal, atGoal, tooLittleData, level, wrongWay, tooFar
        case between(Date, Date)
    }

    public struct Energy: Equatable, Sendable {
        /// Average of the logged days.
        public let intakeKcal: Double
        public let loggedDays: Int
        /// What the weight says: negative when more was used than eaten.
        public let balanceKcal: Double
        public var usedKcal: Double { intakeKcal - balanceKcal }
    }

    public let trend: WeightTrend
    public let cautions: [Caution]
    /// Show the goal, the planned pace, the projection and the energy estimate.
    public let showsPlan: Bool
    public let projection: Projection
    public let energy: Energy?

    /// Losing faster than this share of body weight a week, in percent, is too fast for most people.
    public static let fastLossPercent = 1.0
    /// The usual line for underweight in adults (WHO).
    public static let underweightBMI = 18.5
    private static let kcalPerKg = 7700.0

    public init(_ input: Input, now: Date, calendar: Calendar = .current) {
        let trend = WeightTrend(input.weighIns, now: now, calendar: calendar)
        let current = trend.latest?.kg
        let pace = trend.pace?.kgPerWeek
        let wantsGain = input.goalKg.flatMap { goal in current.map { goal > $0 } } ?? (input.plannedKgPerWeek > 0)
        let wantsLoss = input.goalKg.flatMap { goal in current.map { goal < $0 - 0.5 } } ?? false || input.plannedKgPerWeek < 0
        let adult = (TargetCalculator.age(input.stats, now: now) ?? 18) >= 18
        func bmi(_ kg: Double?) -> Double? {
            guard let kg, let cm = input.stats.heightCm, cm > 0 else { return nil }
            return kg / (cm / 100 * cm / 100)
        }

        var cautions: [Caution] = []
        if let gain = RapidWeightGain.find(in: input.weighIns, conditions: input.conditions, now: now) { cautions.append(.fluid(gain)) }
        if input.conditions.contains("pregnancy") { cautions.append(.pregnancy) }
        if !adult, wantsLoss || (pace ?? 0) < 0 { cautions.append(.under18) }
        if let loss = RapidWeightLoss.find(in: input.weighIns, now: now) {
            cautions.append(.rapidLoss(loss))
        } else if let pace, let current, -pace / current * 100 > Self.fastLossPercent {
            cautions.append(.fastLoss(percent: -pace / current * 100))
        }
        if adult, let goal = bmi(input.goalKg), goal < Self.underweightBMI {
            cautions.append(.goalTooLow)
        } else if adult, !wantsGain, let body = bmi(current), body < Self.underweightBMI {
            cautions.append(.lowBodyWeight)
        }
        let recent = DayWindow.last(WeightTrend.paceDays, before: now, calendar: calendar)
        let logged = input.days.filter { recent.contains($0.day) }
        let lately = DayWindow.last(14, before: now, calendar: calendar)
        if input.plan.isLow(logged.filter { lately.contains($0.day) }) { cautions.append(.lowIntake) }

        showsPlan = cautions.isEmpty
        self.cautions = cautions
        self.trend = trend
        projection = cautions.isEmpty ? Self.project(goalKg: input.goalKg, trend: trend, now: now) : .withheld

        // Half the days, or the average says more about what was logged than about what was eaten.
        if cautions.isEmpty, let pace, logged.count >= WeightTrend.paceDays / 2,
           let intake = TrendNutrient.calories.average(of: logged) {
            let energy = Energy(intakeKcal: intake, loggedDays: logged.count, balanceKcal: pace * Self.kcalPerKg / 7)
            self.energy = energy.usedKcal > 0 ? energy : nil
        } else {
            energy = nil
        }
    }

    private static func project(goalKg: Double?, trend: WeightTrend, now: Date) -> Projection {
        guard let goalKg else { return .noGoal }
        guard let current = trend.latest?.kg else { return .tooLittleData }
        // Said before the pace matters, and before it is known.
        if GoalForecast(weightKg: current, goalKg: goalKg, weeklyRateKg: 0) == .atGoal { return .atGoal }
        guard let pace = trend.pace else { return .tooLittleData }
        // The range touches zero: the weight may not be moving at all.
        if pace.range.contains(0) { return .level }
        guard case .weeks = GoalForecast(weightKg: current, goalKg: goalKg, weeklyRateKg: pace.kgPerWeek) else { return .wrongWay }
        let weeks = [pace.range.lowerBound, pace.range.upperBound].map { (goalKg - current) / $0 }.sorted()
        guard weeks[1] <= 104 else { return .tooFar }
        return .between(now.addingTimeInterval(weeks[0] * 7 * 86_400), now.addingTimeInterval(weeks[1] * 7 * 86_400))
    }
}

// MARK: - Words

extension WeightPlanAnalysis.Caution {
    public func text(forDoctor: Bool, format: (Double) -> String) -> String {
        switch self {
        case .fluid(let gain):
            return forDoctor ? gain.flag(format: format).text : gain.advice(format: format)
        case .pregnancy:
            return forDoctor ? "Pregnant: the weight plan is not shown."
                : "Weight is meant to change during pregnancy, so there is no weight plan here. Your doctor or midwife can tell you what is right for you."
        case .under18:
            return forDoctor ? "Under 18: the weight-loss plan is not shown."
                : "Bodies are still growing under 18, so NutraVision doesn't show a weight-loss plan. Your doctor can help you find what is healthy for you."
        case .rapidLoss(let loss):
            return forDoctor ? loss.flag(format: format).text : Self.slowDown
        case .fastLoss(let percent):
            let shown = percent.formatted(.number.precision(.fractionLength(1)))
            return forDoctor ? "Losing about \(shown)% of body weight a week" : Self.slowDown
        case .goalTooLow:
            return forDoctor ? "Goal weight is in the underweight BMI range."
                : "Your goal weight is below the range that is healthy for most adults. Please talk to your doctor about a goal that is right for you."
        case .lowBodyWeight:
            return forDoctor ? "Weight is in the underweight BMI range."
                : "Your weight is below the range that is healthy for most adults. Please talk to your doctor or dietitian about what your body needs."
        case .lowIntake:
            return IntakePlan.lowIntakeNote(forDoctor: forDoctor)
        }
    }

    private static let slowDown = "Your weight is going down faster than is safe for most people, whether or not you meant it to. "
        + "Please talk to your doctor soon, and don't cut back on food further."
}

extension WeightPlanAnalysis {
    /// What the numbers mean, in plain sentences. `format` writes a kg value in the reader's unit.
    public func explanation(plannedKgPerWeek planned: Double, format: (Double) -> String) -> [String] {
        guard trend.latest != nil else { return [] }
        var out = ["The trend smooths out the daily ups and downs from water, salt and meals. It says more than any single weigh-in."]
        guard let pace = trend.pace else {
            return out + ["Three or more weigh-ins over at least two weeks are needed to work out a pace."]
        }
        guard showsPlan else { return out }
        let off = pace.kgPerWeek - planned
        if abs(off) < 0.15 || pace.range.contains(planned) {
            out.append(abs(planned) < 0.01 ? "The weight is holding steady, as planned." : "The pace is close to the plan.")
        } else if abs(planned) < 0.01 {
            out.append("The plan is to hold steady, and the weight has moved \(off > 0 ? "up" : "down") by about \(format(abs(off))) a week.")
        } else if (planned < 0) != (pace.kgPerWeek < 0) {
            out.append("The weight is moving the other way from the plan. That can have many reasons, such as medicines, sleep, stress or fluid, and is worth raising with a doctor or dietitian.")
        } else if abs(pace.kgPerWeek) < abs(planned) {
            out.append("The pace is slower than planned. That is common, and slower changes often last longer. Check with a doctor or dietitian before changing how much you eat.")
        } else {
            out.append("The pace is faster than planned. A calorie target closer to what the body uses would bring it back to the plan.")
        }
        return out
    }
}
