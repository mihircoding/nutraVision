import Foundation

/// A line on a nutrition label. The raw value is how `MissingNutrients` names it.
public enum LabelNutrient: String, CaseIterable, Sendable {
  case calories, fat, saturatedFat = "saturated fat", carbs, sugar, fiber, protein, sodium, potassium, phosphorus

  public var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
  public var unit: String {
    switch self {
    case .calories: return "kcal"
    case .sodium, .potassium, .phosphorus: return "mg"
    default: return "g"
    }
  }
  /// The most `NumberInput` takes for it.
  public var range: ClosedRange<Double> {
    switch unit {
    case "kcal": return NumberInput.kcal
    case "mg": return NumberInput.milligrams
    default: return NumberInput.grams
    }
  }
  /// Few labels list these, and the diary keeps "not listed" apart from 0 for them.
  public var isOptional: Bool { self == .potassium || self == .phosphorus }
}

/// What a nutrition label says, read from a photo on the phone. A number that wasn't found is absent, never 0.
public struct LabelReading: Equatable, Sendable {
  public enum Basis: Equatable, Sendable {
    case serving, container, per100g, per100ml

    public var title: String {
      switch self {
      case .serving: return "Per serving"
      case .container: return "Per container"
      case .per100g: return "Per 100 g"
      case .per100ml: return "Per 100 ml"
      }
    }
  }

  public struct Column: Equatable, Sendable {
    public var basis: Basis
    public var values: [LabelNutrient: Double]

    public init(basis: Basis, values: [LabelNutrient: Double]) {
      self.basis = basis
      self.values = values
    }

    /// The required lines that weren't found.
    public var missing: [LabelNutrient] { LabelNutrient.allCases.filter { !$0.isOptional && values[$0] == nil } }
  }

  /// "2/3 cup (55 g)"; nil when the label's serving size wasn't found.
  public var servingDesc: String?
  /// In `servingUnit`.
  public var servingAmount: Double?
  /// "g" or "ml"
  public var servingUnit = "g"
  public var servingsPerContainer: Double?
  /// At least one, in the label's order.
  public var columns: [Column]

  /// How one serving of the food is described when the numbers come from `column`, and its weight (or ml) if known.
  public func serving(of column: Column) -> (desc: String, amount: Double?) {
    switch column.basis {
    case .per100g: return ("100 g", 100)
    case .per100ml: return ("100 ml", 100)
    case .serving: return (servingDesc ?? "1 serving", servingAmount)
    case .container:
      guard let servingAmount, let servingsPerContainer else { return ("1 container", nil) }
      let total = (servingAmount * servingsPerContainer).rounded()
      return ("1 container (\(Int(total)) \(servingUnit))", total)
    }
  }
}

extension [LabelNutrient: Double] {
  public var nutrients: Nutrients {
    Nutrients(kcal: self[.calories] ?? 0, proteinG: self[.protein] ?? 0, carbsG: self[.carbs] ?? 0, fatG: self[.fat] ?? 0,
              satFatG: self[.saturatedFat] ?? 0, sodiumMg: self[.sodium] ?? 0, fiberG: self[.fiber] ?? 0,
              sugarG: self[.sugar] ?? 0, potassiumMg: self[.potassium], phosphorusMg: self[.phosphorus])
  }

  /// The numbers contradict each other, so at least one was probably misread. Loose: labels round, and fiber, sugar
  /// alcohols and alcohol don't count like other carbs.
  public var lookWrong: Bool {
    if let fat = self[.fat], let sat = self[.saturatedFat], sat > fat { return true }
    if let carbs = self[.carbs], let sugar = self[.sugar], sugar > carbs { return true }
    guard let kcal = self[.calories], let fat = self[.fat], let carbs = self[.carbs], let protein = self[.protein] else { return false }
    let expected = 4 * protein + 4 * carbs + 9 * fat
    return kcal > expected * 1.25 + 20 || kcal < (expected - 4 * (self[.fiber] ?? 0)) * 0.75 - 20
  }
}
