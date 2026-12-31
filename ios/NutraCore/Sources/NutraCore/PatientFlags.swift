import Foundation

public enum PatientFlags {
  /// Days over a limit among `days` (one entry per logged day, oldest to newest), as doctor-facing flag lines.
  public static func flags(days: [Nutrients], targets: Targets, dailyGoalKcal: Double,
                           mineralLimits: MineralLimits = .none) -> [DoctorFlag] {
    let total = days.count
    var checks: [(String, (Nutrients) -> Bool)] = [
      ("Sodium over limit", { $0.sodiumMg > targets.sodiumMg }),
      ("Saturated fat over limit", { $0.satFatG > targets.satFatG }),
      ("Calories over goal", { $0.kcal > dailyGoalKcal * 1.1 }),
    ]
    for mineral in Mineral.allCases {
      guard let limit = mineralLimits[mineral] else { continue }
      checks.append(("\(mineral.title) over limit", { ($0[keyPath: mineral.path] ?? 0) > limit }))
    }
    return checks.compactMap { check in
      let n = days.filter(check.1).count
      return n >= 1 ? DoctorFlag("\(check.0) on \(n) of \(total) logged days") : nil
    }
  }
}
