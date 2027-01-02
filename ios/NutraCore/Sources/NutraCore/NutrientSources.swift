import Foundation

/// Which foods gave the most of one nutrient.
public struct NutrientSources: Equatable, Sendable {
  public struct Source: Equatable, Sendable, Identifiable {
    public let name: String
    public let amount: Double
    /// How often it was logged.
    public let times: Int
    /// Of the total, 0 to 1.
    public let share: Double
    public var id: String { name.lowercased() }
  }

  /// Most first. Foods with none of it are left out.
  public let sources: [Source]
  public let total: Double
  /// Entries that don't give the nutrient, so the real total is higher.
  public let unlisted: Int

  public init(_ nutrient: TrendNutrient, netCarbs: Bool = false, in foods: [(name: String, nutrients: Nutrients)]) {
    var amounts: [String: (name: String, amount: Double, times: Int)] = [:]
    var unlisted = 0
    for food in foods {
      if nutrient.looksMissing(in: food.nutrients) { unlisted += 1 }
      let value = netCarbs && nutrient == .carbs ? food.nutrients.netCarbsG : nutrient.value(in: food.nutrients) ?? 0
      guard value > 0 else { continue }
      let name = food.name.trimmingCharacters(in: .whitespacesAndNewlines)
      let known = amounts[name.lowercased()]
      amounts[name.lowercased()] = (known?.name ?? name, (known?.amount ?? 0) + value, (known?.times ?? 0) + 1)
    }
    let total = amounts.values.reduce(0) { $0 + $1.amount }
    self.total = total
    self.unlisted = unlisted
    sources = amounts.values
      .map { Source(name: $0.name, amount: $0.amount, times: $0.times, share: $0.amount / total) }
      .sorted { ($1.amount, $0.name) < ($0.amount, $1.name) }
  }
}

extension TrendNutrient {
  /// The food's entry has no number for it, or a 0 that is hard to believe.
  public func looksMissing(in food: Nutrients) -> Bool {
    switch self {
    case .sodium: return food.likelyMissing.contains("sodium")
    case .carbs: return food.carbsLookMissing
    case .potassium, .phosphorus: return value(in: food) == nil
    default: return false
    }
  }
}
