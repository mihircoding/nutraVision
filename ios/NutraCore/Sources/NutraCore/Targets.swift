import Foundation

public enum Sex: String, Codable, CaseIterable, Sendable { case male, female, unspecified }

public enum Activity: String, Codable, CaseIterable, Sendable {
  case sedentary, light, moderate, very, extra

  public var multiplier: Double {
    switch self {
    case .sedentary: return 1.2
    case .light: return 1.375
    case .moderate: return 1.55
    case .very: return 1.725
    case .extra: return 1.9
    }
  }

  public var title: String {
    switch self {
    case .sedentary: return "Sedentary"
    case .light: return "Lightly active"
    case .moderate: return "Moderately active"
    case .very: return "Very active"
    case .extra: return "Extra active"
    }
  }
}

public struct BodyStats: Sendable {
  public var sex: Sex
  public var birthDate: Date?
  public var heightCm: Double?
  public var weightKg: Double?
  public var activity: Activity

  public init(sex: Sex, birthDate: Date?, heightCm: Double?, weightKg: Double?, activity: Activity) {
    self.sex = sex
    self.birthDate = birthDate
    self.heightCm = heightCm
    self.weightKg = weightKg
    self.activity = activity
  }
}

public struct Targets: Codable, Equatable, Sendable {
  public var kcal: Double
  public var proteinG: Double
  public var carbsG: Double
  public var fatG: Double
  public var satFatG: Double
  public var sodiumMg: Double
  public var fiberG: Double

  public init(kcal: Double, proteinG: Double, carbsG: Double, fatG: Double, satFatG: Double,
              sodiumMg: Double, fiberG: Double) {
    self.kcal = kcal
    self.proteinG = proteinG
    self.carbsG = carbsG
    self.fatG = fatG
    self.satFatG = satFatG
    self.sodiumMg = sodiumMg
    self.fiberG = fiberG
  }

  enum CodingKeys: String, CodingKey {
    case kcal = "kcal_target"
    case proteinG = "protein_g"
    case carbsG = "carbs_g"
    case fatG = "fat_g"
    case satFatG = "sat_fat_g"
    case sodiumMg = "sodium_mg"
    case fiberG = "fiber_g"
  }

  public static let defaults = Targets(kcal: 2000, proteinG: 100, carbsG: 250, fatG: 67, satFatG: 22,
                                       sodiumMg: 2300, fiberG: 28)
}

extension Targets {
  /// Sets one target, held to what a day can hold: a key held down must not store a 20-digit number, which every
  /// screen that shows it as an `Int` would crash on.
  public mutating func set(_ path: WritableKeyPath<Targets, Double>, to value: Double) {
    let range = path == \Targets.kcal ? NumberInput.kcal : path == \Targets.sodiumMg ? NumberInput.milligrams : NumberInput.grams
    self[keyPath: path] = value.isFinite ? min(max(value, range.lowerBound), range.upperBound) : range.lowerBound
  }

  /// These targets with only the ones that differ between `base` and `edited`. A patient who edits sodium keeps the
  /// protein limit a doctor set meanwhile.
  public func applyingChanges(from base: Targets, to edited: Targets) -> Targets {
    var out = self
    let paths: [WritableKeyPath<Targets, Double>] = [\.kcal, \.proteinG, \.carbsG, \.fatG, \.satFatG, \.sodiumMg, \.fiberG]
    for path in paths where edited[keyPath: path] != base[keyPath: path] { out[keyPath: path] = edited[keyPath: path] }
    return out
  }

  /// Targets a doctor probably mistyped, to confirm before they reach the patient.
  public var unusual: [String] {
    var out: [String] = []
    func check(_ name: String, _ value: Double, _ range: ClosedRange<Double>, _ unit: String) {
      if !range.contains(value) { out.append("\(name) \(Int(value.rounded())) \(unit)") }
    }
    check("Calories", kcal, 800...5000, "kcal")
    check("Protein", proteinG, 20...400, "g")
    check("Sodium", sodiumMg, 500...5000, "mg")
    return out
  }
}

public enum TargetCalculator {
  /// Mifflin-St Jeor BMR; nil when height, weight or birth date is missing.
  public static func bmr(_ s: BodyStats, now: Date) -> Double? {
    guard let h = s.heightCm, let w = s.weightKg, let years = Self.age(s, now: now) else { return nil }
    let age = Double(years)
    let offset: Double
    switch s.sex {
    case .male: offset = 5
    case .female: offset = -161
    case .unspecified: offset = -78
    }
    return 10 * w + 6.25 * h - 5 * age + offset
  }

  public static func age(_ s: BodyStats, now: Date = Date()) -> Int? {
    guard let birth = s.birthDate else { return nil }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
    return cal.dateComponents([.year], from: birth, to: now).year
  }

  /// Nobody pregnant, under 18 or underweight gets a calorie deficit from the app; that is for their doctor to decide.
  public static func allowsWeightLoss(stats: BodyStats, conditionIds: [String], now: Date = Date()) -> Bool {
    if let cm = stats.heightCm, let kg = stats.weightKg, cm > 0,
       kg / (cm / 100 * cm / 100) < WeightPlanAnalysis.underweightBMI { return false }
    return !conditionIds.contains("pregnancy") && (age(stats, now: now) ?? 18) >= 18
  }

  /// The least calories a day the app ever sets as a target.
  public static func minimumKcal(sex: Sex) -> Double {
    switch sex {
    case .male: return 1500
    case .female: return 1200
    case .unspecified: return 1350
    }
  }

  /// Calories a day before rounding, and the weekly change they really give: the lowest safe intake, pregnancy and
  /// being under 18 all hold back the pace asked for. Nil when height, weight or birth date is missing.
  private static func plan(stats: BodyStats, ids: [String], weeklyRateKg: Double, now: Date) -> (kcal: Double, rateKg: Double)? {
    guard let bmr = bmr(stats, now: now) else { return nil }
    let rate = weeklyRateKg < 0 && !allowsWeightLoss(stats: stats, conditionIds: ids, now: now) ? 0 : weeklyRateKg
    let maintenance = bmr * stats.activity.multiplier
    let floor = minimumKcal(sex: stats.sex)
    let wanted = maintenance + rate * 7700 / 7
    let real = wanted < floor ? min((floor - maintenance) * 7 / 7700, max(rate, 0)) : rate
    return (max(wanted + (ids.contains("pregnancy") ? 300 : 0), floor), real)
  }

  /// The weekly change the calorie target gives, which can be slower than the pace asked for.
  public static func realWeeklyRateKg(stats: BodyStats, conditionIds: [String], weeklyRateKg: Double,
                                      now: Date = Date()) -> Double {
    plan(stats: stats, ids: ConditionCatalog.normalized(conditionIds), weeklyRateKg: weeklyRateKg, now: now)?.rateKg
      ?? weeklyRateKg
  }

  public static func targets(stats: BodyStats, conditionIds: [String], weeklyRateKg: Double,
                             now: Date = Date()) -> Targets {
    let ids = ConditionCatalog.normalized(conditionIds)
    let conds = ids.map { ConditionCatalog.condition(id: $0) }
    let primary = conds[0]

    let rawKcal = plan(stats: stats, ids: ids, weeklyRateKg: weeklyRateKg, now: now)?.kcal ?? 2000
    let kcal = (rawKcal / 10).rounded() * 10
    // Kidney disease limits protein even when another condition is primary and sets the split. What that
    // frees goes to carbs and fat in the primary's own proportion.
    var proteinPct = primary.proteinPct
    if ids.contains("ckd") { proteinPct = min(proteinPct, ConditionCatalog.condition(id: "ckd").proteinPct) }
    let rest = (100 - proteinPct) / (100 - primary.proteinPct)
    let satPct = conds.map(\.satFatPctMax).min() ?? 10
    return Targets(
      kcal: kcal,
      proteinG: (kcal * proteinPct / 100 / 4).rounded(),
      carbsG: (kcal * primary.carbsPct * rest / 100 / 4).rounded(),
      fatG: (kcal * primary.fatPct * rest / 100 / 9).rounded(),
      satFatG: (kcal * satPct / 100 / 9).rounded(),
      sodiumMg: conds.map(\.sodiumMg).min() ?? 2300,
      fiberG: conds.map(\.fiberG).max() ?? 28)
  }
}

/// The three nutrients that calories are split over.
public enum Macro: String, CaseIterable, Sendable, Identifiable {
  case protein, carbs, fat

  public var id: String { rawValue }
  public var title: String { rawValue.capitalized }
  public var kcalPerGram: Double { self == .fat ? 9 : 4 }

  public var path: WritableKeyPath<Targets, Double> {
    switch self {
    case .protein: return \.proteinG
    case .carbs: return \.carbsG
    case .fat: return \.fatG
    }
  }
}

// Grams are always what is stored; percent of calories is another way to type and read them.
extension Targets {
  public func percent(_ macro: Macro) -> Double {
    kcal > 0 ? self[keyPath: macro.path] * macro.kcalPerGram / kcal * 100 : 0
  }

  public mutating func setPercent(_ macro: Macro, to percent: Double) {
    let share = percent.isFinite ? min(max(percent, 0), 100) : 0
    set(macro.path, to: kcal * share / 100 / macro.kcalPerGram)
  }

  /// Changes the calories and keeps each macro's share of them, as someone who plans in percent expects.
  public mutating func setKcalKeepingPercents(_ value: Double) {
    let before = kcal
    set(\.kcal, to: value)
    guard before > 0, kcal > 0 else { return }
    for macro in Macro.allCases { set(macro.path, to: self[keyPath: macro.path] * kcal / before) }
  }

  /// 100 when the three add up to the calorie target.
  public var percentTotal: Double { Macro.allCases.reduce(0) { $0 + percent($1) } }
}
