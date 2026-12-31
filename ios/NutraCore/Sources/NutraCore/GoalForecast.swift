import Foundation

/// What a goal weight and a weekly pace add up to, so onboarding can point out a pace that never gets there.
public enum GoalForecast: Equatable, Sendable {
    case atGoal
    /// The pace is zero, so the targets keep the weight as it is.
    case holding
    /// The pace moves away from the goal.
    case wrongWay
    case weeks(Int)

    public init(weightKg: Double, goalKg: Double, weeklyRateKg: Double) {
        let change = goalKg - weightKg
        if abs(change) < 0.5 {
            self = .atGoal
        } else if weeklyRateKg == 0 {
            self = .holding
        } else if (change < 0) != (weeklyRateKg < 0) {
            self = .wrongWay
        } else {
            // Capped: a weight still being typed can be any number, and Int(_:) traps on huge ones.
            self = .weeks(Int(min(max((change / weeklyRateKg).rounded(.up), 1), 5_200)))
        }
    }
}
