import Foundation

/// What a label must name in the US, and what each recipe says it contains.
public enum Allergen: String, CaseIterable, Codable, Sendable {
  case milk, egg, wheat, soy, peanut, treeNut, fish, shellfish, sesame

  public var title: String { self == .treeNut ? "tree nuts" : self == .peanut ? "peanuts" : rawValue }
}

/// One ingredient's nutrients and what it means for a diet. The list is in RecipeFoods.swift.
public struct RecipeFood: Sendable {
  public enum Kind: Sendable { case plant, animalProduct, meat, seafood }

  public let name: String
  /// USDA FoodData Central id.
  public let fdcId: Int
  public let per100g: Nutrients
  public let kind: Kind
  public let contains: Set<Allergen>
  public let hasGluten: Bool
  /// The most in one low-FODMAP serving; nil = no limit that matters, 0 = leave it out.
  public let fodmapMaxG: Double?
  /// Soft and easy on a sore gut once cooked: no tough skins, seeds, nuts, beans or coarse fiber.
  public let isGentle: Bool

  init(_ name: String, fdc: Int, _ per100g: Nutrients, kind: Kind = .plant, contains: Set<Allergen> = [],
       gluten: Bool = false, fodmapMaxG: Double? = nil, gentle: Bool = true) {
    self.name = name
    self.fdcId = fdc
    self.per100g = per100g
    self.kind = kind
    self.contains = contains
    self.hasGluten = gluten || contains.contains(.wheat)
    self.fodmapMaxG = fodmapMaxG
    self.isGentle = gentle
  }
}

/// An ingredient and how much the whole recipe takes, as weighed before cooking.
public struct RecipeIngredient: Sendable {
  public let food: RecipeFood
  public let grams: Double
  /// The same amount as a kitchen measure: 1.5 and "cup".
  public let amount: Double
  public let unit: String

  init(_ food: RecipeFood, _ grams: Double, _ amount: Double, _ unit: String = "") {
    self.food = food
    self.grams = grams
    self.amount = amount
    self.unit = unit
  }

  public var nutrients: Nutrients { food.per100g.scaled(by: grams / 100) }

  /// "1 1/2 cups (120 g)", for `factor` times the recipe.
  public func measure(factor: Double = 1) -> String {
    let scaledGrams = grams * factor
    let weight = scaledGrams < 10 ? String(format: "%.1f", scaledGrams).replacingOccurrences(of: ".0", with: "")
      : String(Int(scaledGrams.rounded()))
    return [KitchenAmount.text(amount * factor), KitchenAmount.unit(unit, for: amount * factor), "(\(weight) g)"]
      .filter { !$0.isEmpty }.joined(separator: " ")
  }
}

enum KitchenAmount {
  private static let fractions: [(Double, String)] = [
    (0, ""), (0.125, "1/8"), (0.25, "1/4"), (0.333, "1/3"), (0.5, "1/2"), (0.667, "2/3"), (0.75, "3/4"), (1, ""),
  ]

  /// To the nearest fraction a measuring cup has: 1.33 is "1 1/3". The grams beside it are exact.
  static func text(_ value: Double) -> String {
    guard value.isFinite, value > 0 else { return "0" }
    let whole = Int(value)
    let part = value - Double(whole)
    let nearest = fractions.min { abs($0.0 - part) < abs($1.0 - part) } ?? (0, "")
    if nearest.0 == 1 { return String(whole + 1) }
    if nearest.1.isEmpty { return whole == 0 ? "1/8" : String(whole) }
    return whole == 0 ? nearest.1 : "\(whole) \(nearest.1)"
  }

  static func unit(_ unit: String, for value: Double) -> String {
    let counted = ["cup", "clove", "slice", "fillet", "sprig", "can"]
    return value > 1.05 && counted.contains(unit) ? unit + "s" : unit
  }
}

/// A recipe written for this app. Its nutrition is always added up from the ingredients, never typed in.
/// Not to be confused with `Recipe`, a link to the GI Nutrition Foundation's site.
public struct HomeRecipe: Sendable, Identifiable, Hashable {
  public let id: String
  public let title: String
  public let summary: String
  public let meal: Meal
  public let servings: Int
  /// Start to finish, without time in the fridge.
  public let minutes: Int
  /// The conditions it was written for, checked by HomeRecipeTests. Celiac disease is worked out from the ingredients.
  public let conditions: Set<String>
  public let isMediterranean: Bool
  public let ingredients: [RecipeIngredient]
  public let steps: [String]
  /// What to change or watch for, by condition id.
  public let tips: [String: String]
  /// For one serving.
  public let perServing: Nutrients

  /// `conditions` is a list of ids with spaces between them.
  init(_ id: String, _ title: String, _ summary: String, _ meal: Meal, servings: Int, minutes: Int,
       for conditions: String, mediterranean: Bool = false, _ ingredients: [RecipeIngredient],
       steps: [String], tips: [String: String] = [:]) {
    self.id = id
    self.title = title
    self.summary = summary
    self.meal = meal
    self.servings = servings
    self.minutes = minutes
    var ids = Set(conditions.split(separator: " ").map(String.init))
    ids.insert("general")
    if !ingredients.contains(where: { $0.food.hasGluten }) { ids.insert("celiac") }
    self.conditions = ids
    self.isMediterranean = mediterranean
    self.ingredients = ingredients
    self.steps = steps
    self.tips = tips
    self.perServing = ingredients.map(\.nutrients).sum().scaled(by: 1 / Double(servings))
  }

  public static func == (l: HomeRecipe, r: HomeRecipe) -> Bool { l.id == r.id }
  public func hash(into hasher: inout Hasher) { hasher.combine(id) }

  public var allergens: [Allergen] {
    let all = Set(ingredients.flatMap(\.food.contains))
    return Allergen.allCases.filter(all.contains)
  }

  public var hasGluten: Bool { ingredients.contains { $0.food.hasGluten } }

  /// "Contains milk, tree nuts." Gluten from barley isn't an allergen on US labels, so it is named too.
  public var allergenText: String {
    var names = allergens.map(\.title)
    if hasGluten { names.append("gluten") }
    return names.isEmpty ? "None of the 9 major allergens, and no gluten ingredients."
      : "Contains " + names.joined(separator: ", ") + "."
  }
}

/// Ways of eating that aren't a condition.
public enum RecipeStyle: String, CaseIterable, Identifiable, Sendable {
  case mediterranean, vegetarian, vegan, lowCarb, highProtein, glutenFree, dairyFree

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .mediterranean: return "Mediterranean"
    case .vegetarian: return "Vegetarian"
    case .vegan: return "Vegan"
    case .lowCarb: return "Low-carb"
    case .highProtein: return "High-protein"
    case .glutenFree: return "Gluten-free"
    case .dairyFree: return "Dairy-free"
    }
  }

  /// All but Mediterranean follow from the ingredients, so a recipe can't be mislabeled.
  public func includes(_ recipe: HomeRecipe) -> Bool {
    let kinds = Set(recipe.ingredients.map(\.food.kind))
    let n = recipe.perServing
    switch self {
    case .mediterranean: return recipe.isMediterranean
    case .vegetarian: return kinds.isDisjoint(with: [.meat, .seafood])
    case .vegan: return kinds == [.plant]
    case .lowCarb: return n.netCarbsG <= (recipe.meal == .snack ? 10 : 20)
    case .highProtein: return n.proteinG >= (recipe.meal == .snack ? 12 : 25)
    case .glutenFree: return !recipe.hasGluten
    case .dairyFree: return !recipe.allergens.contains(.milk)
    }
  }
}

/// One serving's upper limits for a kidney recipe. Mixed meals built to about a third of a typical low-sodium,
/// low-potassium, low-phosphorus day; a dietitian sets the real limits from blood tests.
public enum KidneyServing {
  public static func limits(_ meal: Meal) -> (sodiumMg: Double, potassiumMg: Double, phosphorusMg: Double) {
    meal == .snack ? (150, 200, 100) : (400, 550, 250)
  }
}

public enum RecipeLibrary {
  public static let all: [HomeRecipe] = breakfasts + lunches + dinners + snacks
    + kidneyDiabetes + kidneyHearty + severalConditions

  public static let note = "Nutrition is an estimate, added up from USDA values for the ingredients as weighed before cooking. Brands and portions vary."

  public static func recipe(id: String) -> HomeRecipe? { all.first { $0.id == id } }

  public static func recipes(for conditionId: String) -> [HomeRecipe] { all.filter { $0.conditions.contains(conditionId) } }

  /// Recipes written for every one of these conditions: what suits one can be wrong for another.
  public static func recipes(forAll conditionIds: [String]) -> [HomeRecipe] {
    let ids = ConditionCatalog.normalized(conditionIds)
    return all.filter { $0.conditions.isSuperset(of: ids) }
  }

  /// Recipes for a condition's own page, without those at odds with the reader's other conditions.
  public static func recipes(for conditionId: String, alsoHaving conditionIds: [String]) -> [HomeRecipe] {
    recipes(for: conditionId).filter { $0.conflicts(with: conditionIds).isEmpty }
  }

  /// Matches the title, summary or an ingredient; every word must be there.
  public static func search(_ text: String, in recipes: [HomeRecipe]) -> [HomeRecipe] {
    let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
    guard !words.isEmpty else { return recipes }
    return recipes.filter { recipe in
      let haystack = ([recipe.title, recipe.summary] + recipe.ingredients.map(\.food.name)).joined(separator: " ")
      return words.allSatisfy { haystack.localizedCaseInsensitiveContains($0) }
    }
  }
}

extension HomeRecipe {
  /// What is wrong with the ingredients for these conditions. `HealthVerdict` only sees a food's name, and
  /// "Lentil soup" doesn't say there is onion in it.
  public func conflicts(with conditionIds: [String]) -> [VerdictReason] {
    var out: [VerdictReason] = []
    for id in conditionIds where !conditions.contains(id) {
      switch id {
      case "celiac":
        out.append(VerdictReason(severity: .bad, text: "Contains gluten"))
      case "eoe":
        let triggers: [Allergen] = [.milk, .egg, .wheat, .soy, .peanut, .treeNut, .fish, .shellfish]
        let found = triggers.filter(allergens.contains)
        if !found.isEmpty {
          out.append(VerdictReason(severity: .caution, text: "Common EoE triggers: " + found.map(\.title).joined(separator: ", ")))
        }
      case "ibs":
        let high = highFodmapFoods
        if !high.isEmpty {
          out.append(VerdictReason(severity: .caution, text: "High-FODMAP: " + high.prefix(3).joined(separator: ", ").lowercased()))
        }
      case "ckd":
        let limits = KidneyServing.limits(meal)
        var high: [String] = []
        if perServing.sodiumMg > limits.sodiumMg { high.append("sodium") }
        if perServing.potassiumMg ?? 0 > limits.potassiumMg { high.append("potassium") }
        if perServing.phosphorusMg ?? 0 > limits.phosphorusMg { high.append("phosphorus") }
        if !high.isEmpty {
          out.append(VerdictReason(severity: .caution, text: "High in " + high.joined(separator: " and ") + " for a kidney diet"))
        }
      case "ibd":
        if ingredients.contains(where: { !$0.food.isGentle }) {
          out.append(VerdictReason(severity: .caution, text: "May be too coarse during an IBD flare"))
        }
      default:
        break
      }
    }
    return out
  }

  /// Ingredients over the amount that is low-FODMAP in one serving.
  public var highFodmapFoods: [String] {
    ingredients.filter { item in
      guard let limit = item.food.fodmapMaxG else { return false }
      return item.grams / Double(servings) > limit
    }.map(\.food.name)
  }

  /// The app's verdict on one serving, lowered when an ingredient doesn't suit the person.
  public func verdict(_ verdict: Verdict, conditionIds: [String]) -> Verdict {
    let found = conflicts(with: conditionIds)
    guard !found.isEmpty else { return verdict }
    let order: [Severity] = [.bad, .caution, .good]
    // The ingredients say more than the name.
    let all = found + verdict.reasons.filter { !HealthVerdict.nameOnly.contains($0.text) }
    let bad = verdict.level == .notRecommended || found.contains { $0.severity == .bad }
    let reasons = order.flatMap { severity in all.filter { $0.severity == severity } }
    return Verdict(level: bad ? .notRecommended : .moderation, reasons: Array(reasons.prefix(2)))
  }
}
