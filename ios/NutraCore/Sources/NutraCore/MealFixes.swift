import Foundation

/// One tap instead of typing grams, relative to what the scan estimated.
public enum PortionPreset: Double, CaseIterable, Identifiable, Sendable {
  case half = 0.5, smaller = 0.75, same = 1, larger = 1.25, muchLarger = 1.5, double = 2

  public var id: Double { rawValue }
  public var title: String {
    switch self {
    case .half: return "Half as much"
    case .smaller: return "A little less"
    case .same: return "As estimated"
    case .larger: return "A little more"
    case .muchLarger: return "Half as much again"
    case .double: return "Twice as much"
    }
  }
}

/// Fat and sauce that a photo doesn't show. Nutrients per 100 g from USDA FoodData Central, SR Legacy (public domain);
/// `fdc` is the entry's id.
public struct AddedFat: Equatable, Identifiable, Sendable {
  public let name: String
  public let fdc: Int
  public let gramsPerTablespoon: Double
  public let per100g: Nutrients

  public var id: Int { fdc }
  public func nutrients(tablespoons: Double) -> Nutrients { per100g.scaled(by: gramsPerTablespoon * tablespoons / 100) }

  /// The amounts offered, in tablespoons.
  public static let amounts: [(title: String, tablespoons: Double)] = [("1 teaspoon", 1.0 / 3), ("1 tablespoon", 1), ("2 tablespoons", 2)]

  public static let all = [
    AddedFat(name: "Cooking oil", fdc: 172370, gramsPerTablespoon: 13.6,  // soybean; all oils have about the same calories
             per100g: Nutrients(kcal: 884, fatG: 100, satFatG: 15.251, potassiumMg: 0, phosphorusMg: 0)),
    AddedFat(name: "Butter, salted", fdc: 173410, gramsPerTablespoon: 14.2,
             per100g: Nutrients(kcal: 717, proteinG: 0.85, carbsG: 0.06, fatG: 81.11, satFatG: 51.368, sodiumMg: 643, sugarG: 0.06,
                                potassiumMg: 24, phosphorusMg: 24)),
    AddedFat(name: "Creamy dressing", fdc: 173592, gramsPerTablespoon: 15,  // ranch
             per100g: Nutrients(kcal: 430, proteinG: 1.32, carbsG: 5.9, fatG: 44.54, satFatG: 6.964, sodiumMg: 901, sugarG: 4.69,
                                potassiumMg: 64, phosphorusMg: 186)),
    AddedFat(name: "Italian dressing", fdc: 171019, gramsPerTablespoon: 14.7,
             per100g: Nutrients(kcal: 240, proteinG: 0.41, carbsG: 12.12, fatG: 21.12, satFatG: 2.948, sodiumMg: 993, sugarG: 10.77,
                                potassiumMg: 84, phosphorusMg: 15)),
    AddedFat(name: "Mayonnaise", fdc: 171009, gramsPerTablespoon: 13.8,
             per100g: Nutrients(kcal: 680, proteinG: 0.96, carbsG: 0.57, fatG: 74.85, satFatG: 11.703, sodiumMg: 635, sugarG: 0.57,
                                potassiumMg: 20, phosphorusMg: 21)),
  ]
}

/// What someone types about a meal for the AI. The server refuses longer texts (`MAX_TEXT`, `MAX_NOTE` in vision.ts).
public enum MealText {
  public static let descriptionLimit = 500
  public static let noteLimit = 200

  /// Cut at `limit`, counted as the server does (UTF-16), and never through the middle of a character.
  public static func clipped(_ text: String, to limit: Int) -> String {
    guard text.utf16.count > limit else { return text }
    var out = "", count = 0
    for character in text {
      count += character.utf16.count
      if count > limit { break }
      out.append(character)
    }
    return out
  }

  /// Something to look up: at least two letters or digits.
  public static func isUsable(_ text: String) -> Bool { text.filter { $0.isLetter || $0.isNumber }.count >= 2 }
}
