import Foundation

/// AHA/ACC 2017 adult blood pressure categories, plus low (under 90/60).
public enum BloodPressureCategory: Int, Sendable, Comparable, CaseIterable {
  case low, normal, elevated, stage1, stage2, crisis

  /// The higher of the two numbers' categories decides. In pregnancy 160/110 is already an emergency (ACOG).
  public static func classify(systolic: Int, diastolic: Int, pregnant: Bool = false) -> BloodPressureCategory {
    if pregnant, systolic >= 160 || diastolic >= 110 { return .crisis }
    if systolic > 180 || diastolic > 120 { return .crisis }
    if systolic >= 140 || diastolic >= 90 { return .stage2 }
    if systolic >= 130 || diastolic >= 80 { return .stage1 }
    if systolic < 90 || diastolic < 60 { return .low }
    if systolic >= 120 { return .elevated }
    return .normal
  }

  public var title: String {
    switch self {
    case .low: return "Low"
    case .normal: return "Normal"
    case .elevated: return "Elevated"
    case .stage1: return "High (stage 1)"
    case .stage2: return "High (stage 2)"
    case .crisis: return "Very high"
    }
  }

  /// Minutes until measuring again, when the reading calls for it.
  public var recheckMinutes: Int? { self == .crisis ? 5 : nil }

  public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// When a glucose reading was taken; the targets differ before and after eating.
public enum GlucoseContext: String, Codable, Sendable, CaseIterable {
  case fasting, beforeMeal = "before_meal", afterMeal = "after_meal", bedtime, other

  public var title: String {
    switch self {
    case .fasting: return "Fasting"
    case .beforeMeal: return "Before a meal"
    case .afterMeal: return "1–2 h after a meal"
    case .bedtime: return "Bedtime"
    case .other: return "Other"
    }
  }
}

/// ADA targets for most non-pregnant adults with diabetes: 80–130 mg/dL before meals, under 180
/// after; under 70 is low and under 54 is very low. 250 and over is flagged as very high.
/// In pregnancy the goals are under 95 before meals, 140 one hour after and 120 two hours after.
public enum GlucoseCategory: Int, Sendable, Comparable {
  case veryLow, low, inRange, high, veryHigh

  public static let mgPerMmol = 18.0

  public static func classify(mgDl: Double, context: GlucoseContext, pregnant: Bool = false) -> GlucoseCategory {
    if mgDl < 54 { return .veryLow }
    if mgDl < 70 { return .low }
    if mgDl >= 250 { return .veryHigh }
    if pregnant { return mgDl >= (context == .fasting || context == .beforeMeal ? 95 : 140) ? .high : .inRange }
    switch context {
    case .fasting, .beforeMeal: return mgDl > 130 ? .high : .inRange
    case .afterMeal, .bedtime, .other: return mgDl > 180 ? .high : .inRange
    }
  }

  public var title: String {
    switch self {
    case .veryLow: return "Very low"
    case .low: return "Low"
    case .inRange: return "In range"
    case .high: return "High"
    case .veryHigh: return "Very high"
    }
  }

  /// Minutes until checking again after treating a low.
  public var recheckMinutes: Int? { self <= .low ? 15 : nil }

  public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// Catches a glucose number typed in the other unit, which would turn a low reading into a very high one or back.
public enum GlucoseUnitCheck {
  /// Under 35 mg/dL is rare, and the same number in mmol/L is common and high. Over 33.3 mmol/L is beyond what
  /// most meters show, and the same number in mg/dL can be dangerously low.
  public static func looksLikeOtherUnit(_ entered: Double, isMmol: Bool) -> Bool {
    entered > 0 && (isMmol ? entered > 33.3 : entered < 35)
  }
}

/// One doctor-facing line about a patient's recent days.
public struct DoctorFlag: Equatable, Sendable, Hashable {
  public let text: String
  /// Worth a look today rather than at the next visit.
  public let isUrgent: Bool

  public init(_ text: String, urgent: Bool = false) {
    self.text = text
    isUrgent = urgent
  }
}

/// Doctor-facing flag lines from a patient's recent readings and fluid totals, like `PatientFlags`.
public enum VitalFlags {
  public static func flags(bloodPressure: [(systolic: Int, diastolic: Int)],
                           glucose: [(mgDl: Double, context: GlucoseContext)],
                           fluidDays: [Double], fluidLimitMl: Double?, pregnant: Bool = false) -> [DoctorFlag] {
    var out: [DoctorFlag] = []
    let bp = bloodPressure.map { BloodPressureCategory.classify(systolic: $0.systolic, diastolic: $0.diastolic, pregnant: pregnant) }
    let crises = bp.filter { $0 == .crisis }.count
    if crises > 0 {
      out.append(DoctorFlag("Blood pressure \(pregnant ? "160/110 or higher in pregnancy" : "over 180/120") \(times(crises))", urgent: true))
    }
    let stage2 = bp.filter { $0 >= .stage2 }.count
    if stage2 > crises {  // counts the crises too, but adds nothing when there is only those
      out.append(DoctorFlag("Blood pressure 140/90 or higher\(pregnant ? " in pregnancy" : "") on \(stage2) of \(bp.count) readings", urgent: pregnant))
    }
    let low = bp.filter { $0 == .low }.count
    if low > 0 { out.append(DoctorFlag("Blood pressure under 90/60 \(times(low))")) }
    let g = glucose.map { GlucoseCategory.classify(mgDl: $0.mgDl, context: $0.context, pregnant: pregnant) }
    let lows = g.filter { $0 <= .low }.count
    let veryLow = g.filter { $0 == .veryLow }.count
    if lows > 0 {
      out.append(DoctorFlag("Low glucose (under 70) \(times(lows))" + (veryLow > 0 ? ", including \(veryLow) under 54" : ""),
                            urgent: veryLow > 0))
    }
    let veryHigh = g.filter { $0 == .veryHigh }.count
    if veryHigh > 0 { out.append(DoctorFlag("Glucose 250 or higher \(times(veryHigh))", urgent: true)) }
    let high = g.filter { $0 == .high }.count
    if pregnant, high > 0 { out.append(DoctorFlag("Glucose above the usual pregnancy goals on \(high) of \(g.count) readings")) }
    if let limit = fluidLimitMl, limit > 0 {
      let over = fluidDays.filter { $0 > limit }.count
      if over > 0 { out.append(DoctorFlag("Fluids over limit on \(over) of \(fluidDays.count) logged days")) }
    }
    return out
  }

  private static func times(_ n: Int) -> String { n == 1 ? "once" : "\(n) times" }
}

/// What a doctor works out by hand from a list of readings.
public enum ReadingSummary {
  /// "Average 134/82 over 12 readings"; nil without readings.
  public static func bloodPressure(_ readings: [(systolic: Int, diastolic: Int)]) -> String? {
    guard !readings.isEmpty else { return nil }
    func mean(_ values: [Int]) -> Int { Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()) }
    return "Average \(mean(readings.map(\.systolic)))/\(mean(readings.map(\.diastolic))) over \(count(readings.count))"
  }

  /// "75% from 70 to 180 (9 of 12 readings), 1 low"; nil without readings. The share of finger-stick or typed readings,
  /// not a sensor's "time in range". `format` writes a mg/dL value in the reader's unit.
  public static func glucose(mgDl readings: [Double], format: (Double) -> String) -> String? {
    guard !readings.isEmpty else { return nil }
    let inRange = readings.filter { (70...180).contains($0) }.count
    let lows = readings.filter { $0 < 70 }.count
    let percent = Int((Double(inRange) / Double(readings.count) * 100).rounded())
    return "\(percent)% from \(format(70)) to \(format(180)) (\(inRange) of \(count(readings.count)))"
      + (lows > 0 ? ", \(lows) low" : "")
  }

  /// "Fasting: average 142 (8 readings)" for each time of day with at least two readings, which shows whether to look at
  /// the night or at meals. Empty when there is only one such time: the overall line says it already.
  public static func glucoseByTime(_ readings: [(mgDl: Double, context: GlucoseContext)], format: (Double) -> String) -> [String] {
    let lines: [String] = GlucoseContext.allCases.compactMap { context in
      let values = readings.filter { $0.context == context }.map(\.mgDl)
      guard values.count >= 2 else { return nil }
      return "\(context.title): average \(format(values.reduce(0, +) / Double(values.count))) (\(count(values.count)))"
    }
    return lines.count > 1 ? lines : []
  }

  private static func count(_ n: Int) -> String { n == 1 ? "1 reading" : "\(n) readings" }
}
