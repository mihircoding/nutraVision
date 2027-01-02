import Foundation

/// The two minerals kidney patients count.
public enum Mineral: String, CaseIterable, Sendable {
  case potassium, phosphorus

  public var title: String { rawValue.capitalized }
  public var path: KeyPath<Nutrients, Double?> { self == .potassium ? \.potassiumMg : \.phosphorusMg }
}

/// Daily limits a patient's care team gave them; nil = none. The app never suggests one: it depends on blood tests.
public struct MineralLimits: Equatable, Sendable {
  public var potassiumMg: Double?
  public var phosphorusMg: Double?

  public static let none = MineralLimits()

  public init(potassiumMg: Double? = nil, phosphorusMg: Double? = nil) {
    self.potassiumMg = potassiumMg
    self.phosphorusMg = phosphorusMg
  }

  public subscript(_ mineral: Mineral) -> Double? { mineral == .potassium ? potassiumMg : phosphorusMg }

  /// The minerals someone is counting: any with a limit, and potassium with kidney disease.
  public func counted(conditionIds: [String]) -> [Mineral] {
    Mineral.allCases.filter { self[$0] != nil || ($0 == .potassium && conditionIds.contains("ckd")) }
  }
}

/// How much of a mineral some foods add up to, and how many of them don't say.
public struct MineralIntake: Equatable, Sendable {
  public let knownMg: Double
  public let unlisted: Int

  public init(_ mineral: Mineral, in foods: [Nutrients]) {
    let values = foods.compactMap { $0[keyPath: mineral.path] }
    knownMg = values.reduce(0, +)
    unlisted = foods.count - values.count
  }

  /// "2 foods don't list it"; nil when all do. Without this a low total reads as a safe one.
  public var note: String? {
    unlisted == 0 ? nil : unlisted == 1 ? "1 food doesn't list it" : "\(unlisted) foods don't list it"
  }
}
