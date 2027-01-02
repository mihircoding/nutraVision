import Foundation

/// Which logged days look complete. A day with only breakfast logged says what was logged, not what was eaten, and
/// would make it look as if the body needs less than it does.
public struct FullDays: Equatable, Sendable {
    public let days: [LoggedDay]
    /// Days that look half logged.
    public let leftOut: Int

    /// Left out: days under 60% of the person's own usual day, or under half of what the body uses at rest.
    public init(_ logged: [LoggedDay], stats: BodyStats, now: Date) {
        let sorted = logged.map(\.total.kcal).sorted()
        guard !sorted.isEmpty else {
            days = []
            leftOut = 0
            return
        }
        let half = sorted.count / 2
        let usual = sorted.count % 2 == 1 ? sorted[half] : (sorted[half - 1] + sorted[half]) / 2
        let least = max(usual * 0.6, (TargetCalculator.bmr(stats, now: now) ?? 0) * 0.5)
        days = logged.filter { $0.total.kcal >= least }
        leftOut = logged.count - days.count
    }
}

extension WeightPlanAnalysis.Energy {
    /// Half the days, or the average says more about what was logged than about what was eaten.
    static let enoughDays = WeightTrend.paceDays / 2
    /// Water, salt and hormones can move the weight by about this much between the start and the end of the weeks.
    private static let waterKg = 0.55

    init?(pace: WeightTrend.Pace, logged: [LoggedDay], stats: BodyStats, now: Date) {
        let full = FullDays(logged, stats: stats, now: now)
        guard full.days.count >= Self.enoughDays, let intake = TrendNutrient.calories.average(of: full.days) else { return nil }
        let perKgAWeek = WeightPlanAnalysis.kcalPerKg / 7
        let count = Double(full.days.count)
        let spread = full.days.reduce(0) { $0 + pow($1.total.kcal - intake, 2) } / (count - 1)
        let intakeError = (spread / count).squareRoot()
        let paceError = (pace.range.upperBound - pace.range.lowerBound) / 2 * perKgAWeek
        let waterError = Self.waterKg / (Double(WeightTrend.paceDays) / 7) * perKgAWeek
        let error = (intakeError * intakeError + paceError * paceError + waterError * waterError).squareRoot()
        self.init(intakeKcal: intake, loggedDays: full.days.count, leftOutDays: full.leftOut,
                  balanceKcal: pace.kgPerWeek * perKgAWeek, marginKcal: 1.64 * error)
        guard usedKcal > 0 else { return nil }
    }
}
