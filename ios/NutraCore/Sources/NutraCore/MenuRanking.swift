import Foundation

/// Who is choosing: their conditions, targets and what they already ate that day. Never leaves the phone.
public struct MenuDiner: Equatable, Sendable {
  public var conditionIds: [String]
  public var targets: Targets
  public var dailyGoalKcal: Double
  public var consumed: Nutrients
  public var mineralLimits: MineralLimits

  public init(conditionIds: [String], targets: Targets, dailyGoalKcal: Double, consumed: Nutrients = .zero,
              mineralLimits: MineralLimits = .none) {
    self.conditionIds = ConditionCatalog.normalized(conditionIds)
    self.targets = targets
    self.dailyGoalKcal = dailyGoalKcal
    self.consumed = consumed
    self.mineralLimits = mineralLimits
  }

  func has(_ ids: String...) -> Bool { ids.contains { conditionIds.contains($0) } }
}

/// How one dish suits one person.
public struct MenuFit: Equatable, Sendable {
  public var level: VerdictLevel
  /// Most important first.
  public var reasons: [VerdictReason]
  /// Nothing in the dish was recognized as a problem, but for this person only the staff can tell.
  public var askStaff: Bool

  /// "OK in moderation" would be wrong for gluten with celiac disease: no amount is.
  public var label: String { askStaff ? "Ask the staff first" : level.rawValue }
}

public struct RankedDish: Identifiable, Equatable, Sendable {
  public var dish: MenuDish
  public var fit: MenuFit
  public var id: UUID { dish.id }
}

/// Ranks a menu with `HealthVerdict`, and is stricter where a guess from a photo could hurt someone: with celiac disease,
/// EoE or kidney disease no restaurant dish is ever a "Good fit".
public enum MenuRanking {
  static let eoeTriggers: Set<MenuAllergen> = [.milk, .gluten, .egg, .soy, .peanut, .treeNut, .fish, .shellfish]

  public static func fit(_ dish: MenuDish, for diner: MenuDiner, portion: Double = 1) -> MenuFit {
    let item = dish.nutrients.scaled(by: portion)
    let verdict = HealthVerdict.evaluate(name: dish.foods, item: item, targets: diner.targets, dailyGoalKcal: diner.dailyGoalKcal,
                                         consumed: diner.consumed, conditionIds: diner.conditionIds, mineralLimits: diner.mineralLimits)
    var first: [VerdictReason] = []
    var askStaff = false
    func add(_ severity: Severity, _ text: String) { first.append(VerdictReason(severity: severity, text: text)) }

    if diner.has("celiac") {
      askStaff = true
      if dish.likelyContains(.gluten) {
        add(.bad, "Likely contains gluten")
      } else {
        add(.caution, "No sign of gluten, but a menu can't rule it out: ask about ingredients and shared fryers")
      }
    }
    if diner.has("eoe") {
      askStaff = true
      let triggers = MenuAllergen.allCases.filter { eoeTriggers.contains($0) && dish.likelyContains($0) }
      if !triggers.isEmpty {
        add(.bad, "Likely contains \(MenuDish.list(triggers.map { $0 == .gluten ? "wheat" : $0.title })), common EoE triggers")
      } else if KeywordFlag.eoeTriggers.matches(dish.foods) {
        add(.bad, "May contain a common EoE trigger")
      } else {
        add(.caution, "No sign of common EoE triggers, but a menu can't rule them out: ask what's in it")
      }
    }
    if diner.has("ckd") { add(.caution, kidneyNote(item)) }
    if item.kcal <= 0 {
      add(.caution, "We couldn't estimate the nutrition of this dish")
    } else if dish.confidence == .low {
      add(.caution, "We're not sure what's in this dish")
    }

    // Said better above.
    let replaced = ["May contain gluten", "Common EoE trigger food"] + HealthVerdict.nameOnly
      + (diner.has("ckd") ? ["Higher in potassium: keep the portion small"] : [])
    let all = first + verdict.reasons.filter { !replaced.contains($0.text) }
    let sorted = all.enumerated().sorted {
      $0.element.severity != $1.element.severity ? $0.element.severity < $1.element.severity : $0.offset < $1.offset
    }.map(\.element)
    let worst = sorted.first?.severity
    let level: VerdictLevel = worst == .bad || verdict.level == .notRecommended ? .notRecommended
      : worst == .caution || verdict.level == .moderation ? .moderation : .goodFit
    return MenuFit(level: level, reasons: Array(sorted.prefix(4)), askStaff: askStaff && level != .notRecommended)
  }

  /// Best first; within a level, the dishes that use up less of the day. Equal ones keep the menu's order.
  public static func rank(_ dishes: [MenuDish], for diner: MenuDiner) -> [RankedDish] {
    let order: [VerdictLevel] = [.goodFit, .moderation, .notRecommended]
    let scored = dishes.enumerated().map { index, dish in
      let fit = fit(dish, for: diner)
      return (ranked: RankedDish(dish: dish, fit: fit), level: order.firstIndex(of: fit.level) ?? 0, strain: strain(dish, diner), index: index)
    }
    return scored.sorted { ($0.level, $0.strain, $0.index) < ($1.level, $1.strain, $1.index) }.map(\.ranked)
  }

  /// What to ask the kitchen for, most important first. The AI's own ideas come last, without any that name a food
  /// this person avoids ("swap the fries for a baked potato" with kidney disease): it doesn't know who is asking.
  public static func requests(_ dish: MenuDish, for diner: MenuDiner, portion: Double = 1) -> [String] {
    let item = dish.nutrients.scaled(by: portion)
    var out: [String] = []
    if diner.has("celiac") { out.append("Ask if it can be made without gluten, on clean surfaces and not in a shared fryer") }
    if diner.has("eoe") { out.append("Ask exactly what's in it, sauces and cooking fat included, and name the foods you avoid") }
    if diner.has("liver", "pregnancy") {
      if KeywordFlag.alcohol.matches(dish.foods) { out.append("Ask if it can be made without wine, beer or spirits") }
      if !dish.allergens.filter({ [.fish, .shellfish, .egg].contains($0) }).isEmpty || KeywordFlag.pregnancyAvoid.matches(dish.foods) {
        out.append("Ask for fish, shellfish, meat and eggs to be cooked all the way through")
      }
    }
    if diner.has("ckd") && KeywordFlag.highPotassium.matches(dish.foods) {
      out.append("Ask to swap potatoes, tomatoes or beans for a small serving of white rice")
    }
    if diner.has("ibs") && KeywordFlag.highFodmap.matches(dish.foods) { out.append("Ask for it without garlic and onion") }
    let salty = item.sodiumMg > 0.3 * diner.targets.sodiumMg || diner.consumed.sodiumMg + item.sodiumMg > diner.targets.sodiumMg
    if salty { out.append("Ask for no added salt, and sauce or dressing on the side") }
    if item.satFatG > 0.3 * diner.targets.satFatG { out.append("Ask for it grilled or baked, without extra butter, cheese or cream") }
    if diner.has("t1_diabetes", "t2_diabetes") {
      if item.netCarbsG > 30 { out.append("Ask for half the rice, pasta, bread or fries") }
      if item.sugarG > 15 { out.append("Ask for no sweet sauce or glaze") }
    }
    if diner.consumed.kcal + item.kcal > diner.dailyGoalKcal { out.append("Ask for a half portion, or to box half before you start") }

    let avoid = diner.conditionIds.compactMap { ConditionCatalog.condition(id: $0).flag }
    let ideas = dish.changes.filter { idea in
      !avoid.contains { $0.matches(idea) } && !(salty && idea.localizedCaseInsensitiveContains("on the side"))
    }
    return Array((out + ideas).prefix(5))
  }

  /// Shown above every menu. The first line is for everyone: the app doesn't know about allergies.
  public static func notes(for diner: MenuDiner) -> [String] {
    var out = ["A photo can't show that a dish is safe for an allergy or celiac disease. Always tell the staff.",
               "Nutrition is estimated from the menu, and kitchens vary."]
    if diner.has("ckd") { out.append("Salt, potassium and phosphorus are the hardest to guess. Keep to the limits your kidney team gave you.") }
    if diner.has("t1_diabetes", "t2_diabetes") { out.append("Don't work out an insulin dose from these carbs.") }
    return out
  }

  private static func kidneyNote(_ item: Nutrients) -> String {
    let known = Mineral.allCases.compactMap { mineral in
      item[keyPath: mineral.path].map { "\(Int($0.rounded())) mg \(mineral.rawValue)" }
    }
    guard known.count == Mineral.allCases.count else { return "No estimate of all its potassium and phosphorus: ask what's in it" }
    return "Roughly \(known.joined(separator: " and ")): keep the portion small"
  }

  /// Share of a day's sodium, saturated fat and calories, and of the minerals kidney patients count. The mineral amounts
  /// only put dishes in order; the app never suggests a limit.
  private static func strain(_ dish: MenuDish, _ diner: MenuDiner) -> Double {
    let item = dish.nutrients
    guard item.kcal > 0 else { return .greatestFiniteMagnitude }  // unknown, so last
    func share(_ amount: Double, _ target: Double) -> Double { target > 0 ? amount / target : 0 }
    var total = share(item.sodiumMg, diner.targets.sodiumMg) + share(item.satFatG, diner.targets.satFatG) + share(item.kcal, diner.targets.kcal)
    if diner.has("t1_diabetes", "t2_diabetes") { total += item.netCarbsG / 45 }
    if diner.has("ckd") { total += (item.potassiumMg ?? 2000) / 2000 + (item.phosphorusMg ?? 1000) / 1000 }
    return total
  }
}

/// What the results list shows.
public struct MenuFilter: Equatable, Sendable {
  public var level: VerdictLevel?
  public var section: String?
  /// Hides dishes that likely contain these. What is left isn't free of them.
  public var hiding: Set<MenuAllergen> = []

  public init() {}

  public func apply(to dishes: [RankedDish]) -> [RankedDish] {
    dishes.filter { item in
      (level == nil || item.fit.level == level) && (section == nil || item.dish.section == section)
        && !hiding.contains { item.dish.likelyContains($0) }
    }
  }
}
