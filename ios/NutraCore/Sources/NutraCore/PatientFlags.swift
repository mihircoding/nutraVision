import Foundation

public enum PatientFlags {
  /// Days over a limit among `days` (one entry per logged day, oldest to newest), as doctor-facing flag lines.
  /// `goals` has each of those days' own calorie goal; without it every day's is `dailyGoalKcal`.
  public static func flags(days: [Nutrients], targets: Targets, dailyGoalKcal: Double, goals: [Double]? = nil,
                           mineralLimits: MineralLimits = .none) -> [DoctorFlag] {
    let total = days.count
    var checks: [(String, (Nutrients) -> Bool)] = [
      ("Sodium over limit", { $0.sodiumMg > targets.sodiumMg }),
      ("Saturated fat over limit", { $0.satFatG > targets.satFatG }),
    ]
    for mineral in Mineral.allCases {
      guard let limit = mineralLimits[mineral] else { continue }
      checks.append(("\(mineral.title) over limit", { ($0[keyPath: mineral.path] ?? 0) > limit }))
    }
    let goal = { (day: Int) -> Double in goals.flatMap { $0.indices.contains(day) ? $0[day] : nil } ?? dailyGoalKcal }
    var counts = checks.map { (name: $0.0, days: days.filter($0.1).count) }
    counts.insert(("Calories over goal", days.enumerated().filter { $0.element.kcal > goal($0.offset) * 1.1 }.count), at: 2)
    return counts.filter { $0.days >= 1 }.map { DoctorFlag("\($0.name) on \($0.days) of \(total) logged days") }
  }
}
