import Foundation

/// Whether the calorie target fits what the food log and the weight say the body uses. Only ever a suggestion, one small
/// step at a time, and not for anyone whose weight moves for other reasons or who shouldn't be losing any.
public struct CalorieCheck: Equatable, Sendable {
    public struct Input: Sendable {
        public var plan: WeightPlanAnalysis.Input
        public var targetKcal: Double
        public var setByDoctor: Bool
        public var hasFluidLimit: Bool
        /// Exercise added back to the goal, averaged over all the days: the target is what's left without it.
        public var addedExerciseKcal: Double
        /// When the target was last changed with this check.
        public var changedAt: Date?

        public init(plan: WeightPlanAnalysis.Input, targetKcal: Double, setByDoctor: Bool, hasFluidLimit: Bool = false,
                    addedExerciseKcal: Double = 0, changedAt: Date? = nil) {
            self.plan = plan
            self.targetKcal = targetKcal
            self.setByDoctor = setByDoctor
            self.hasFluidLimit = hasFluidLimit
            self.addedExerciseKcal = addedExerciseKcal
            self.changedAt = changedAt
        }
    }

    public enum Reason: Equatable, Sendable {
        case setByDoctor, profileIncomplete, fluidConditions
        case caution(WeightPlanAnalysis.Caution)
    }

    public enum Missing: Equatable, Sendable {
        case days(full: Int, leftOut: Int)
        case weighIns(Int)
        /// There are enough, but they don't reach far enough back.
        case longerSpan
        case recentWeighIn
        /// The days and weigh-ins differ too much to say anything useful.
        case unclear
        /// What was logged doesn't add up to what a body needs to keep going, or is far more than it can use.
        case implausible(tooLow: Bool)
    }

    public enum Advice: Equatable, Sendable {
        case fits, paceAsPlanned, atMinimum
        /// Changed with this check not long ago: the next step can wait until then.
        case settling(until: Date)
        case change(toKcal: Double)
        /// The target was under the lowest the app sets.
        case raiseToMinimum(kcal: Double)
    }

    public enum Outcome: Equatable, Sendable {
        case notOffered([Reason])
        case notEnough([Missing])
        case estimate(WeightPlanAnalysis.Energy, Advice)
    }

    public static let neededWeighIns = 4
    public static let neededDays = WeightPlanAnalysis.Energy.enoughDays
    /// The most the target moves at once, in kcal a day.
    public static let step = 100.0
    public static let waitDays = 14
    private static let maxMarginKcal = 400.0
    private static let neededSpanDays = 20.5
    private static let day = 86_400.0

    public let analysis: WeightPlanAnalysis
    public let targetKcal: Double
    public let outcome: Outcome

    public var isOffered: Bool {
        if case .notOffered = outcome { return false }
        return true
    }

    public var suggestedKcal: Double? {
        switch outcome {
        case .estimate(_, .change(let kcal)), .estimate(_, .raiseToMinimum(let kcal)): return kcal
        default: return nil
        }
    }

    public init(_ input: Input, now: Date, calendar: Calendar = .current) {
        let analysis = WeightPlanAnalysis(input.plan, now: now, calendar: calendar)
        self.analysis = analysis
        targetKcal = input.targetKcal
        let reasons = Self.reasons(input, analysis, now: now)
        guard reasons.isEmpty else {
            outcome = .notOffered(reasons)
            return
        }
        let missing = Self.missing(input, analysis, now: now, calendar: calendar)
        guard missing.isEmpty, let energy = analysis.energy, let pace = analysis.trend.pace else {
            outcome = .notEnough(missing.isEmpty ? [.unclear] : missing)
            return
        }
        outcome = .estimate(energy, Self.advice(input, energy, pace, kg: analysis.trend.latest?.kg, now: now, calendar: calendar))
    }

    // MARK: Not for everyone

    private static func reasons(_ input: Input, _ analysis: WeightPlanAnalysis, now: Date) -> [Reason] {
        let stats = input.plan.stats
        var out: [Reason] = input.setByDoctor ? [.setByDoctor] : []
        // The profile doesn't say whether a heart, kidney or liver condition comes with fluid, so all of them count.
        if input.hasFluidLimit || !RapidWeightGain.conditionIds.isDisjoint(with: input.plan.conditions) { out.append(.fluidConditions) }
        out += analysis.cautions.map(Reason.caution)
        let age = TargetCalculator.age(stats, now: now)
        if let age, age < 18, !analysis.cautions.contains(.under18) { out.append(.caution(.under18)) }
        guard age != nil, let cm = stats.heightCm, cm > 0, let kg = analysis.trend.latest?.kg ?? stats.weightKg, kg > 0 else {
            return out.isEmpty ? [.profileIncomplete] : out
        }
        // Also for someone who wants to gain: what they need is for their doctor or dietitian to say.
        if kg / (cm / 100 * cm / 100) < WeightPlanAnalysis.underweightBMI, !analysis.cautions.contains(.lowBodyWeight) {
            out.append(.caution(.lowBodyWeight))
        }
        return out
    }

    // MARK: Enough to go on

    private static func missing(_ input: Input, _ analysis: WeightPlanAnalysis, now: Date, calendar: Calendar) -> [Missing] {
        var out: [Missing] = []
        let window = DayWindow.last(WeightTrend.paceDays, before: now, calendar: calendar)
        let full = FullDays(input.plan.days.filter { window.contains($0.day) }, stats: input.plan.stats, now: now)
        if full.days.count < neededDays { out.append(.days(full: full.days.count, leftOut: full.leftOut)) }

        // The same weigh-ins the pace comes from.
        let newest = analysis.trend.latest?.at
        let recent = analysis.trend.points.filter { point in
            newest.map { $0.timeIntervalSince(point.at) <= (Double(WeightTrend.paceDays) + 0.5) * day } ?? false
                && now.timeIntervalSince(point.at) <= Double(WeightTrend.paceDays + 7) * day
        }
        if recent.count < neededWeighIns {
            out.append(.weighIns(recent.count))
        } else if let first = recent.first, let last = recent.last {
            if last.at.timeIntervalSince(first.at) < neededSpanDays * day { out.append(.longerSpan) }
            if now.timeIntervalSince(last.at) > 8 * day { out.append(.recentWeighIn) }
        }
        guard out.isEmpty, let energy = analysis.energy else { return out }

        if energy.marginKcal > maxMarginKcal { return [.unclear] }
        if let bmr = TargetCalculator.bmr(input.plan.stats, now: now) {
            // Even a quiet day takes more than lying still does.
            if energy.usedKcal < bmr * 1.1 { return [.implausible(tooLow: true)] }
            if energy.usedKcal > bmr * 2.5 { return [.implausible(tooLow: false)] }
        }
        return []
    }

    // MARK: The next step

    /// The pace to aim for: what was planned, but no loss over the app's limits and none past the goal weight.
    static func paceKg(planned: Double, goalKg: Double?, kg: Double?) -> Double {
        if let goalKg, let kg, planned < 0 ? kg <= goalKg + 0.5 : kg >= goalKg - 0.5 { return 0 }
        let fastest = min(1, (kg ?? 100) * WeightPlanAnalysis.fastLossPercent / 100)
        return min(max(planned, -fastest), 1)
    }

    private static func advice(_ input: Input, _ energy: WeightPlanAnalysis.Energy, _ pace: WeightTrend.Pace, kg: Double?,
                               now: Date, calendar: Calendar) -> Advice {
        let target = input.targetKcal
        let least = TargetCalculator.minimumKcal(sex: input.plan.stats.sex)
        // Safety doesn't wait, and doesn't go in small steps.
        if target < least { return .raiseToMinimum(kcal: least) }
        if let changed = input.changedAt, changed <= now,
           let until = calendar.date(byAdding: .day, value: waitDays, to: changed), until > now { return .settling(until: until) }

        let planned = paceKg(planned: input.plan.plannedKgPerWeek, goalKg: input.plan.goalKg, kg: kg)
        let ideal = energy.usedKcal + planned * WeightPlanAnalysis.kcalPerKg / 7 - input.addedExerciseKcal
        if abs(ideal - target) <= energy.marginKcal { return .fits }
        if ideal > target { return .change(toKcal: (min(ideal, target + step) / 10).rounded(.down) * 10) }
        // Less food is only worth suggesting when the weight isn't already doing what was planned.
        if pace.kgPerWeek <= planned || pace.range.contains(planned) { return .paceAsPlanned }
        let lower = max((max(ideal, target - step) / 10).rounded(.up) * 10, least)
        return lower < target ? .change(toKcal: lower) : .atMinimum
    }
}

// MARK: - Words

extension CalorieCheck.Reason {
    /// For the person themselves. `format` writes a kg value in their unit.
    public func text(format: (Double) -> String) -> String {
        switch self {
        case .setByDoctor:
            return "Your doctor set your calorie target, so any change is theirs to make. If it doesn't feel right, tell them: what you logged can help them decide."
        case .profileIncomplete:
            return "Add your birth date, height and weight in Profile & Goals first, so NutraVision can check that this is safe for you."
        case .fluidConditions:
            return "With a heart, kidney or liver condition or a fluid limit, weight can move because of fluid, not food. An estimate from your weight could be badly wrong, so please look at your calorie target together with your care team."
        case .caution(let caution):
            return caution.text(forDoctor: false, format: format)
        }
    }
}

extension CalorieCheck.Missing {
    public var text: String {
        switch self {
        case .days(let full, let leftOut):
            let left = leftOut == 0 ? ""
                : leftOut == 1 ? " One day looks half logged, so it doesn't count." : " \(leftOut) days look half logged, so they don't count."
            return "Fully logged days: \(full) of the \(CalorieCheck.neededDays) needed from the last 4 weeks.\(left)"
        case .weighIns(let count):
            return "Days with a weigh-in: \(count) of the \(CalorieCheck.neededWeighIns) needed from the last 4 weeks. Once a week is enough."
        case .longerSpan:
            return "Your weigh-ins are close together. They need to cover at least 3 weeks, because water alone can move your weight for days."
        case .recentWeighIn:
            return "Your last weigh-in is more than a week old."
        case .unclear:
            return "Your weigh-ins or your days differ too much from each other to tell. A few more weeks may make it clearer."
        case .implausible(let tooLow):
            return tooLow
                ? "What you logged adds up to less than a body usually needs, so some food or drinks are probably missing from your diary. That happens to almost everyone. If you really are eating this little, please talk to your doctor or dietitian."
                : "What you logged adds up to far more than most bodies use. Some foods may have been logged twice or with too large a serving, or your weight may be changing for another reason."
        }
    }
}

extension CalorieCheck {
    /// Why the target can stay, or what a change would mean. Nothing when there is no estimate.
    public var adviceText: String? {
        guard case .estimate(_, let advice) = outcome else { return nil }
        switch advice {
        case .fits: return "Your target fits what your diary and your weight show. There's no need to change it."
        case .paceAsPlanned: return "Your weight is already moving in line with your plan, or faster, so there's no reason for a lower target."
        case .atMinimum: return "Your target is already at the lowest NutraVision sets. Please talk to your doctor or dietitian before eating less."
        case .settling(let until):
            return "You changed your target a short while ago. Give your body time to settle: you can check again from \(until.formatted(.dateTime.month(.wide).day()))."
        case .change(let kcal):
            return kcal > targetKcal
                ? "Your body seems to use more than your target allows for. This is a small step up."
                : "Your body seems to use less than your target assumes. This is a small step, not the whole difference."
        case .raiseToMinimum: return "Your target is below the lowest NutraVision sets. This would bring it up to that."
        }
    }
}
