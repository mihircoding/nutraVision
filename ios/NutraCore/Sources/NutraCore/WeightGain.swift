import Foundation

public struct WeighIn: Equatable, Sendable {
  public let at: Date
  public let kg: Double

  public init(at: Date, kg: Double) {
    self.at = at
    self.kg = kg
  }
}

/// A fast gain that may be fluid rather than fat. Limits from the American Heart Association's heart failure self-check:
/// 3 lb in a day or 5 lb in a week.
public struct RapidWeightGain: Equatable, Sendable {
  public let kg: Double
  /// At least 1.
  public let days: Int

  /// Conditions in which the body can hold on to fluid.
  public static let conditionIds: Set<String> = ["heart_disease", "ckd", "liver"]
  /// How far back weigh-ins are needed.
  public static let lookbackDays = 15

  private static let day = 86_400.0
  private static let lb = 0.45359237

  /// Judged from the newest weigh-in, so it clears once the weight is down again; nil when that one is over a week old.
  public static func find(in weighIns: [WeighIn], conditions: [String], now: Date) -> RapidWeightGain? {
    guard !conditionIds.isDisjoint(with: conditions),
          let latest = weighIns.max(by: { $0.at < $1.at }), now.timeIntervalSince(latest.at) <= 7 * day else { return nil }
    // Half a day of slack: nobody steps on the scale at the same minute every morning.
    func gain(within days: Double, atLeast pounds: Double, apart: Double = 0) -> RapidWeightGain? {
      let earlier = weighIns.filter {
        let gap = latest.at.timeIntervalSince($0.at)
        return gap > apart * day && gap <= (days + 0.5) * day
      }
      guard let lowest = earlier.min(by: { $0.kg < $1.kg }) else { return nil }
      let kg = latest.kg - lowest.kg
      guard kg >= pounds * lb - 0.01 else { return nil }  // weights are stored rounded
      return RapidWeightGain(kg: kg, days: max(1, Int((latest.at.timeIntervalSince(lowest.at) / day).rounded())))
    }
    return gain(within: 7, atLeast: 5) 
      // Meals and clothes add this much between a morning and an evening weigh-in.
      ?? gain(within: 1, atLeast: 3, apart: 0.5)
  }

  private var period: String { days == 1 ? "a day" : "\(days) days" }

  public func flag(format: (Double) -> String) -> DoctorFlag {
    DoctorFlag("Weight up \(format(kg)) in \(period), possible fluid", urgent: true)
  }

  /// For the patient.
  public func advice(format: (Double) -> String) -> String {
    "Your weight went up \(format(kg)) in \(period). With your condition, that can mean your body is holding fluid. "
      + "Call your doctor today, unless they gave you different limits. If you're short of breath at rest, have chest pain, "
      + "or feel faint or confused, call 911. If one of the weigh-ins is wrong, delete it under Weight."
  }
}
