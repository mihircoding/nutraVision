import Foundation

public enum MenuAllergen: String, CaseIterable, Sendable {
  case gluten, milk, egg, fish, shellfish, peanut, treeNut = "tree_nut", soy, sesame

  public var title: String { self == .treeNut ? "tree nuts" : self == .peanut ? "peanuts" : rawValue }
}

/// A dish read from a photo of a menu (`analyze-menu`). Everything beyond the printed text is the AI's estimate.
public struct MenuDish: Identifiable, Equatable, Sendable, Decodable {
  public enum Confidence: String, Sendable { case high, medium, low }

  public var id = UUID()  // local only
  public var name: String
  public var description: String
  public var section: String
  public var price: String
  /// The whole dish as restaurants usually serve it; `nutrients` are for this much.
  public var grams: Double
  public var nutrients: Nutrients
  /// What it contains or usually contains. An allergen that isn't here can still be in the dish.
  public var allergens: [MenuAllergen]
  public var ingredients: [String]
  public var confidence: Confidence
  /// What a kitchen could change, written without knowing who is asking. See `MenuRanking.requests`.
  public var changes: [String]

  public init(name: String, description: String = "", section: String = "", price: String = "", grams: Double = 400,
              nutrients: Nutrients, allergens: [MenuAllergen] = [], ingredients: [String] = [],
              confidence: Confidence = .high, changes: [String] = []) {
    self.name = name
    self.description = description
    self.section = section
    self.price = price
    self.grams = grams
    self.nutrients = nutrients
    self.allergens = allergens
    self.ingredients = ingredients
    self.confidence = confidence
    self.changes = changes
  }

  enum CodingKeys: String, CodingKey {
    case name, description, section, price, grams, nutrients, allergens, ingredients, confidence, changes
  }

  /// Allergens and confidence levels this version doesn't know are skipped, so a newer server can't break an older app.
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    self.init(
      name: try c.decode(String.self, forKey: .name),
      description: try c.decodeIfPresent(String.self, forKey: .description) ?? "",
      section: try c.decodeIfPresent(String.self, forKey: .section) ?? "",
      price: try c.decodeIfPresent(String.self, forKey: .price) ?? "",
      grams: try c.decode(Double.self, forKey: .grams),
      nutrients: try c.decode(Nutrients.self, forKey: .nutrients),
      allergens: (try c.decodeIfPresent([String].self, forKey: .allergens) ?? []).compactMap(MenuAllergen.init),
      ingredients: try c.decodeIfPresent([String].self, forKey: .ingredients) ?? [],
      confidence: Confidence(rawValue: try c.decodeIfPresent(String.self, forKey: .confidence) ?? "") ?? .low,
      changes: try c.decodeIfPresent([String].self, forKey: .changes) ?? [])
  }

  /// Everything known to be in the dish, one food per line as `KeywordFlag` reads them.
  var foods: String { ([name, description] + ingredients).filter { !$0.isEmpty }.joined(separator: "\n") }

  /// False never means "free of it".
  public func likelyContains(_ allergen: MenuAllergen) -> Bool {
    allergens.contains(allergen) || (allergen == .gluten && KeywordFlag.gluten.matches(foods))
  }

  /// "Likely contains milk and fish."; nil when the menu gives no sign of any.
  public var allergenNote: String? {
    let likely = MenuAllergen.allCases.filter(likelyContains).map(\.title)
    return likely.isEmpty ? nil : "Likely contains \(Self.list(likely))."
  }

  static func list(_ words: [String]) -> String {
    words.count < 2 ? words.joined() : words.dropLast().joined(separator: ", ") + " and " + words[words.count - 1]
  }
}
