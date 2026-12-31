import Foundation

/// A loss of 5% or more in 30 days: a sign of malnutrition when it isn't meant, and fast even when it is.
public struct RapidWeightLoss: Equatable, Sendable {
  public let kg: Double
  public let percent: Double
  public let days: Int

  /// How far back weigh-ins are needed: 30 days before a newest one that may be a week old.
  public static let lookbackDays = 38

  private static let day = 86_400.0

  /// The newest weigh-in against the highest of the 30 days before it; nil when the newest is over a week old.
  public static func find(in weighIns: [WeighIn], now: Date) -> RapidWeightLoss? {
    guard let latest = weighIns.max(by: { $0.at < $1.at }), now.timeIntervalSince(latest.at) <= 7 * day else { return nil }
    let earlier = weighIns.filter { $0.at < latest.at && latest.at.timeIntervalSince($0.at) <= 30.5 * day }
    guard let highest = earlier.max(by: { $0.kg < $1.kg }), highest.kg > 0 else { return nil }
    let kg = highest.kg - latest.kg
    let percent = kg / highest.kg * 100
    guard percent >= 5 else { return nil }
    return RapidWeightLoss(kg: kg, percent: percent, days: max(1, Int((latest.at.timeIntervalSince(highest.at) / day).rounded())))
  }

  /// Doesn't say it was unintended: that's for the doctor to ask.
  public func flag(format: (Double) -> String) -> DoctorFlag {
    DoctorFlag("Weight down \(format(kg)) (\(Int(percent.rounded(.down)))%) in \(days == 1 ? "a day" : "\(days) days")")
  }
}
