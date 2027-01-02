import Foundation

/// The little the app leaves for its widgets: today's totals and who they belong to, never a food, name or condition.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
  public enum Account: String, Codable, Sendable { case signedOut, settingUp, patient, doctor }

  public struct Line: Codable, Equatable, Sendable, Identifiable {
    public var nutrient: TrendNutrient
    public var eaten: Double
    public var target: Double
    /// A limit to stay under rather than an amount to reach.
    public var isLimit: Bool
    /// Some foods don't list it, so the real total may be higher.
    public var isIncomplete: Bool

    public var id: String { nutrient.rawValue }
    public var isOver: Bool { isLimit && eaten.rounded() > target }
    public var fraction: Double { target > 0 ? min(max(eaten / target, 0), 1) : 0 }
    /// "1,200 of 2,300 mg", or "1,200+ of 2,000 mg" when foods leave it out.
    public var amount: String {
      "\(CaloriesToday.number(eaten))\(isIncomplete ? "+" : "") of \(CaloriesToday.number(target)) \(nutrient.unit)"
    }
    public var spoken: String {
      "\(nutrient.title), \(isIncomplete ? "at least " : "")\(CaloriesToday.number(eaten)) of \(CaloriesToday.number(target)) \(nutrient.unit)"
    }
  }

  public var account: Account
  /// Whose totals these are, so that the next person to sign in never sees them.
  public var owner: UUID?
  /// The local day of the totals, as a `DayKey`.
  public var day: String?
  public var calories: CaloriesToday?
  /// The goal before exercise: what tomorrow starts with.
  public var baseGoalKcal: Double?
  /// That goal for each weekday, Sunday first, when they differ.
  public var weekdayGoals: [Double]?
  public var lines: [Line] = []

  /// Any state without totals.
  public init(_ account: Account) { self.account = account }

  public init(owner: UUID, day: Date, foods: [Nutrients], exerciseKcal: Double, plan: IntakePlan, goals: DayGoals? = nil,
              calendar: Calendar = .current) {
    let total = foods.sum()
    account = .patient
    self.owner = owner
    self.day = DayKey.key(for: day, calendar: calendar)
    calories = CaloriesToday(eaten: total.kcal, goal: (goals?.kcal(on: day, calendar: calendar) ?? plan.targets.kcal) + exerciseKcal)
    baseGoalKcal = plan.targets.kcal
    weekdayGoals = goals?.byWeekday
    lines = Self.nutrients(for: plan).compactMap { nutrient in
      plan.target(nutrient).map { target in
        Line(nutrient: nutrient, eaten: nutrient.value(in: total) ?? 0, target: target, isLimit: plan.aim(nutrient) == .limit,
             isIncomplete: nutrient.mineral.map { MineralIntake($0, in: foods).unlisted > 0 } ?? false)
      }
    }
  }

  /// The three that matter most: limits from the care team, then each condition's first choice, then their second.
  static func nutrients(for plan: IntakePlan) -> [TrendNutrient] {
    let wanted = plan.conditions.map(mostWatched)
    let all = plan.nutrients.filter { $0.mineral != nil } + wanted.map(\.0) + wanted.map(\.1) + [.protein, .carbs, .fat]
    var picked: [TrendNutrient] = []
    for nutrient in all where !picked.contains(nutrient) { picked.append(nutrient) }
    return Array(picked.prefix(3))
  }

  private static func mostWatched(_ condition: String) -> (TrendNutrient, TrendNutrient) {
    switch condition {
    case "t1_diabetes", "t2_diabetes": return (.carbs, .fiber)
    case "hypertension", "heart_disease": return (.sodium, .satFat)
    case "high_cholesterol": return (.satFat, .fiber)
    case "ckd", "liver": return (.sodium, .protein)
    case "endurance": return (.carbs, .protein)
    default: return (.protein, .carbs)
    }
  }
}

/// What a widget shows at one moment.
public enum WidgetContent: Equatable, Sendable {
  /// Nothing readable yet: the app hasn't run since the widget was added, or the two can't share a folder.
  case unknown
  case signedOut, settingUp, doctor
  /// A day the app hasn't seen yet. Yesterday's totals are gone, and today's aren't known to be zero.
  case newDay(goalKcal: Double)
  case today(CaloriesToday, [WidgetSnapshot.Line])

  public init(_ snapshot: WidgetSnapshot?, at date: Date, calendar: Calendar = .current) {
    guard let snapshot else { self = .unknown; return }
    switch snapshot.account {
    case .signedOut: self = .signedOut
    case .settingUp: self = .settingUp
    case .doctor: self = .doctor
    case .patient:
      guard let calories = snapshot.calories, let goal = snapshot.baseGoalKcal else { self = .unknown; return }
      guard snapshot.day != DayKey.key(for: date, calendar: calendar) else { self = .today(calories, snapshot.lines); return }
      let weekday = calendar.component(.weekday, from: date) - 1
      let goals = snapshot.weekdayGoals ?? []
      self = .newDay(goalKcal: goals.indices.contains(weekday) ? goals[weekday] : goal)
    }
  }

  /// When to draw: now, and at midnight, so that the day ends without the app or the network.
  public static func moments(from now: Date, calendar: Calendar = .current) -> [Date] {
    guard let midnight = calendar.dateInterval(of: .day, for: now)?.end, midnight > now else { return [now] }
    return [now, midnight]
  }

  /// Shown instead of numbers; nil when there are some.
  public var message: String? {
    switch self {
    case .unknown: return "Open NutraVision to see today"
    case .signedOut: return "Sign in to see today"
    case .settingUp: return "Finish setting up in the app"
    case .doctor: return "Widgets show a patient's own diary"
    case .newDay, .today: return nil
    }
  }

  /// Doctors and people who aren't signed in have no diary to add to.
  public var canAdd: Bool { message == nil || self == .unknown }
}

extension TrendNutrient: Codable {}
