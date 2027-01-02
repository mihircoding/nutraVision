import Foundation

/// What a person chose about their goals beyond the daily targets. Kept in `profiles.goal_settings`.
public struct GoalSettings: Codable, Equatable, Sendable {
  public var higherDays: HigherDays?
  public var mealSplit: MealSplit?

  public init(higherDays: HigherDays? = nil, mealSplit: MealSplit? = nil) {
    self.higherDays = higherDays
    self.mealSplit = mealSplit
  }

  enum CodingKeys: String, CodingKey {
    case higherDays = "higher_days"
    case mealSplit = "meal_split"
  }

  /// A part that makes no sense is left out: it must not keep the whole profile from loading.
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    higherDays = try? c.decodeIfPresent(HigherDays.self, forKey: .higherDays)
    mealSplit = try? c.decodeIfPresent(MealSplit.self, forKey: .mealSplit)
  }
}

/// Weekdays with a higher calorie goal, such as training days. The other days go down by as much, so the week's
/// average stays at the target.
public struct HigherDays: Codable, Equatable, Sendable {
  /// 1 = Sunday to 7 = Saturday, as in `Calendar`. One to six of them.
  public let days: Set<Int>
  public let extraKcal: Double

  public static let extraRange: ClosedRange<Double> = 50...500

  public init?(days: Set<Int>, extraKcal: Double) {
    guard (1...6).contains(days.count), days.allSatisfy((1...7).contains), Self.extraRange.contains(extraKcal) else { return nil }
    self.days = days
    self.extraKcal = extraKcal
  }

  enum CodingKeys: String, CodingKey {
    case days
    case extraKcal = "extra_kcal"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let valid = Self(days: Set(try c.decode([Int].self, forKey: .days)), extraKcal: try c.decode(Double.self, forKey: .extraKcal)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a week of goals"))
    }
    self = valid
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(days.sorted(), forKey: .days)
    try c.encode(extraKcal, forKey: .extraKcal)
  }
}

/// The calorie goal of each weekday. Everything that shows or judges a day's calories gets its goal here.
public struct DayGoals: Equatable, Sendable {
  /// Why every day has the same goal, whatever was chosen.
  public enum Block: Equatable, Sendable {
    /// A doctor's target is theirs: the same number every day, as they set it.
    case setByDoctor
    case cautions([WeightPlanAnalysis.Caution])
    /// The other days would have to go under the safe minimum.
    case noRoom
  }

  /// The daily target, which the week averages.
  public let average: Double
  /// Sunday first; nil when every day is the same.
  public let byWeekday: [Double]?

  public var varies: Bool { byWeekday != nil }

  public init(everyDay kcal: Double) {
    average = kcal
    byWeekday = nil
  }

  /// `minimumKcal` is the least any day may get. No day goes more than a fifth below the target either: big swings
  /// between days are hard on people who struggle with food.
  public init(target: Double, higher: HigherDays?, minimumKcal: Double) {
    average = target
    guard let higher, let room = Self.room(below: target, minimumKcal: minimumKcal) else {
      byWeekday = nil
      return
    }
    let count = Double(higher.days.count)
    let cut = higher.extraKcal * count / (7 - count)
    let scale = min(1, room / cut)
    byWeekday = (1...7).map { higher.days.contains($0) ? target + higher.extraKcal * scale : target - cut * scale }
  }

  static func room(below target: Double, minimumKcal: Double) -> Double? {
    let room = target - max(minimumKcal, target * 0.8)
    return room >= 50 ? room : nil
  }

  public func kcal(on date: Date, calendar: Calendar = .current) -> Double {
    guard let byWeekday else { return average }
    return byWeekday[(calendar.component(.weekday, from: date) - 1) % 7]
  }
}

/// A person whose calorie goal may differ by weekday.
public struct GoalOwner: Sendable {
  public var targetKcal: Double
  public var setByDoctor: Bool
  public var stats: BodyStats
  public var conditions: [String]
  public var goalKg: Double?
  public var weeklyRateKg: Double

  public init(targetKcal: Double, setByDoctor: Bool, stats: BodyStats, conditions: [String], goalKg: Double?, weeklyRateKg: Double) {
    self.targetKcal = targetKcal
    self.setByDoctor = setByDoctor
    self.stats = stats
    self.conditions = conditions
    self.goalKg = goalKg
    self.weeklyRateKg = weeklyRateKg
  }

  /// The cautions of the weight plan that follow from the profile alone, so that a doctor's phone and the patient's
  /// come to the same goal. Those from weigh-ins and the food log are checked where the days are chosen.
  public func cautions(now: Date = Date()) -> [WeightPlanAnalysis.Caution] {
    WeightPlanAnalysis(.init(weighIns: stats.weightKg.map { [WeighIn(at: now, kg: $0)] } ?? [], goalKg: goalKg,
                             plannedKgPerWeek: weeklyRateKg, stats: stats, conditions: conditions, days: [],
                             plan: IntakePlan(targets: .defaults, sex: stats.sex)), now: now).cautions
  }

  public func block(now: Date = Date()) -> DayGoals.Block? {
    if setByDoctor { return .setByDoctor }
    let found = cautions(now: now)
    if !found.isEmpty { return .cautions(found) }
    return DayGoals.room(below: targetKcal, minimumKcal: TargetCalculator.minimumKcal(sex: stats.sex)) == nil ? .noRoom : nil
  }

  public func goals(_ higher: HigherDays?, now: Date = Date()) -> DayGoals {
    guard let higher, block(now: now) == nil else { return DayGoals(everyDay: targetKcal) }
    return DayGoals(target: targetKcal, higher: higher, minimumKcal: TargetCalculator.minimumKcal(sex: stats.sex))
  }
}

// MARK: - Goals per meal

/// Each meal's part of the day, in percent. Always adds up to 100.
public struct MealShares: Codable, Equatable, Sendable {
  public let breakfast: Int
  public let lunch: Int
  public let dinner: Int
  public let snack: Int

  /// A starting point to change, not advice.
  public static let even = MealShares(breakfast: 25, lunch: 30, dinner: 30, snack: 15)!

  public init?(breakfast: Int, lunch: Int, dinner: Int, snack: Int) {
    let all = [breakfast, lunch, dinner, snack]
    guard all.allSatisfy((0...100).contains), all.reduce(0, +) == 100 else { return nil }
    self.breakfast = breakfast
    self.lunch = lunch
    self.dinner = dinner
    self.snack = snack
  }

  public init?(_ share: (Meal) -> Int) {
    self.init(breakfast: share(.breakfast), lunch: share(.lunch), dinner: share(.dinner), snack: share(.snack))
  }

  enum CodingKeys: String, CodingKey { case breakfast, lunch, dinner, snack }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    guard let valid = Self(breakfast: try c.decode(Int.self, forKey: .breakfast), lunch: try c.decode(Int.self, forKey: .lunch),
                           dinner: try c.decode(Int.self, forKey: .dinner), snack: try c.decode(Int.self, forKey: .snack)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Meals don't add up to 100%"))
    }
    self = valid
  }

  public subscript(_ meal: Meal) -> Int {
    switch meal {
    case .breakfast: return breakfast
    case .lunch: return lunch
    case .dinner: return dinner
    case .snack: return snack
    }
  }
}

/// How the day's calories and carbs are spread over the meals. Carbs have their own split: with diabetes they are
/// often planned evenly while the calories aren't.
public struct MealSplit: Codable, Equatable, Sendable {
  public var kcal: MealShares
  public var carbs: MealShares

  public init(kcal: MealShares = .even, carbs: MealShares = .even) {
    self.kcal = kcal
    self.carbs = carbs
  }

  public func goal(for meal: Meal, dayKcal: Double, dayCarbsG: Double) -> MealGoal {
    MealGoal(kcal: dayKcal * Double(kcal[meal]) / 100, carbsG: dayCarbsG * Double(carbs[meal]) / 100)
  }
}

public struct MealGoal: Equatable, Sendable {
  public let kcal: Double
  public let carbsG: Double
}
