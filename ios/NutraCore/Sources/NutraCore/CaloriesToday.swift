import Foundation

/// Today's calories against the goal, as the widgets show them and Siri says them.
public struct CaloriesToday: Codable, Equatable, Sendable {
  public var eaten: Double
  /// The target, plus exercise when the profile adds it back.
  public var goal: Double

  public init(eaten: Double, goal: Double) {
    self.eaten = eaten
    self.goal = goal
  }

  /// Rounded first, so the last half calorie never reads "0 kcal over".
  private var left: Double { (goal - eaten).rounded() }
  public var isOver: Bool { left < 0 }
  /// "640", left or over.
  public var amount: String { Self.number(abs(left)) }
  public var caption: String { isOver ? "kcal over" : "kcal left" }
  /// How much of the ring to fill.
  public var fraction: Double { goal > 0 ? min(max(eaten / goal, 0), 1) : 0 }

  public var spoken: String {
    if eaten <= 0 { return "Nothing is logged yet today. Your goal is \(Self.number(goal)) kcal." }
    return isOver
      ? "You're about \(amount) kcal over today's goal of \(Self.number(goal))."
      : "You have about \(amount) kcal left of today's \(Self.number(goal))."
  }

  static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0))) }
}

/// What Siri says after a drink is logged.
public enum DrinkLogged {
  /// `totalMl` is nil when today's total couldn't be loaded: then a limit must not seem to be respected.
  public static func text(ml: Double, totalMl: Double?, limitMl: Double?) -> String {
    let number = CaloriesToday.number
    let logged = "Logged \(number(ml)) ml of water."
    guard let totalMl else {
      return limitMl == nil ? logged : logged + " I couldn't check today's total against your limit."
    }
    guard let limitMl else { return logged + " That's \(number(totalMl)) ml today." }
    return logged + (totalMl > limitMl
      ? " That's \(number(totalMl)) ml today, over your limit of \(number(limitMl)) ml."
      : " That's \(number(totalMl)) of your \(number(limitMl)) ml limit today.")
  }
}
