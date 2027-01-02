import Foundation

public enum Severity: Int, Comparable, Sendable {
  case bad, caution, good
  public static func < (l: Severity, r: Severity) -> Bool { l.rawValue < r.rawValue }
}

public struct VerdictReason: Equatable, Sendable {
  public var severity: Severity
  public var text: String
  public init(severity: Severity, text: String) {
    self.severity = severity
    self.text = text
  }
}

public enum VerdictLevel: String, Sendable {
  case goodFit = "Good fit"
  case moderation = "OK in moderation"
  case notRecommended = "Not recommended"
}

public struct Verdict: Equatable, Sendable {
  public var level: VerdictLevel
  public var reasons: [VerdictReason]
  public init(level: VerdictLevel, reasons: [VerdictReason]) {
    self.level = level
    self.reasons = reasons
  }
}

public enum HealthVerdict {
  /// What a name alone can't settle. Where more than the name is known, something better is said.
  static let nameOnly = [noGlutenInName, oatsNeedLabel, noTriggerInName]
  static let noGlutenInName = "No gluten in the name, but check the label"
  static let oatsNeedLabel = "Oats only if the label says gluten-free"
  static let noTriggerInName = "No common trigger in the name, but check the label"

  public static func evaluate(name: String, item: Nutrients, targets: Targets, dailyGoalKcal: Double,
                              consumed: Nutrients, conditionIds: [String],
                              mineralLimits: MineralLimits = .none) -> Verdict {
    let idList = conditionIds.isEmpty ? ["general"] : conditionIds
    let ids = Set(idList)
    func has(_ xs: String...) -> Bool { xs.contains { ids.contains($0) } }
    func n(_ x: Double) -> Int { Int(x.rounded()) }

    var out: [VerdictReason] = []
    func add(_ s: Severity, _ t: String) { out.append(VerdictReason(severity: s, text: t)) }

    // keyword flags, first so that two sodium lines can't push an allergy or alcohol warning past the cap
    for id in idList {
      guard let flag = ConditionCatalog.condition(id: id).flag else { continue }
      guard flag.matches(name) else {
        // Only the name was checked, and plenty of foods with gluten don't show it there.
        if flag == .gluten { add(.good, KeywordFlag.oats.matches(name) ? oatsNeedLabel : noGlutenInName) }
        if flag == .eoeTriggers { add(.good, noTriggerInName) }
        continue
      }
      switch flag {
      case .gluten: add(.bad, "May contain gluten")
      case .pregnancyAvoid: add(.bad, "Not advised during pregnancy")
      case .highFodmap: add(.caution, "High-FODMAP ingredient")
      case .alcohol: add(.bad, "Alcohol isn't safe with liver disease")
      case .eoeTriggers: add(.caution, "Common EoE trigger food")
      case .highPotassium:
        // The food's own number, when it has one: a few slices of banana are fine. Not for a plate, where another
        // food's number says nothing about the banana's.
        if let mg = item.potassiumMg, !name.contains(where: \.isNewline) {
          if mg > 200 { add(.caution, "Higher in potassium, \(n(mg)) mg: keep the portion small") }
        } else {
          add(.caution, "Higher in potassium: keep the portion small")
        }
      case .rawShellfish: add(.bad, "Raw shellfish is risky with liver disease")
      case .softCheese, .oats: break  // no condition's own flag
      }
    }
    if has("liver") && KeywordFlag.rawShellfish.matches(name) {
      add(.bad, "Raw shellfish is risky with liver disease")
    }

    if has("pregnancy") && KeywordFlag.softCheese.matches(name) {
      // Most feta sold is pasteurized, so it gets the note but not the yellow mark.
      add(name.localizedCaseInsensitiveContains("feta") ? .good : .caution, "Soft cheese: only if the label says pasteurized")
    }

    // item sodium / day sodium
    let sodiumSev: Severity = has("hypertension", "heart_disease", "ckd", "liver") ? .bad : .caution
    if item.sodiumMg > 0.4 * targets.sodiumMg {
      // A zero target would make the percentage infinite (and Int(inf) traps), so word it without one.
      let pct = targets.sodiumMg > 0 ? ", \(n(item.sodiumMg / targets.sodiumMg * 100))% of your daily limit" : ""
      add(sodiumSev, "High sodium, \(n(item.sodiumMg)) mg\(pct)")
    }
    if consumed.sodiumMg + item.sodiumMg > targets.sodiumMg {
      add(sodiumSev, "Puts you over today's sodium limit")
    }

    // potassium and phosphorus, against the limit the care team gave
    for mineral in Mineral.allCases {
      guard let limit = mineralLimits[mineral], limit > 0, let mg = item[keyPath: mineral.path], mg > 0 else { continue }
      if (consumed[keyPath: mineral.path] ?? 0) + mg > limit {
        add(.bad, "Puts you over today's \(mineral.rawValue) limit")
      } else if mg > 0.4 * limit {
        add(.caution, "High \(mineral.rawValue), \(n(mg)) mg, \(n(mg / limit * 100))% of your daily limit")
      }
    }

    // saturated fat
    if item.satFatG > 0.3 * targets.satFatG {
      let sev: Severity = has("heart_disease", "high_cholesterol") && item.satFatG > 0.5 * targets.satFatG ? .bad : .caution
      add(sev, "High saturated fat, \(n(item.satFatG)) g")
    }

    // diabetes
    if has("t1_diabetes", "t2_diabetes") {
      let net = item.netCarbsG
      if net > 45 { add(.bad, "High carbs, \(n(net)) g net carbs") }
      else if net > 30 { add(.caution, "High carbs, \(n(net)) g net carbs") }
      if item.sugarG > 25 { add(.bad, "High sugar, \(n(item.sugarG)) g") }
      else if item.sugarG > 15 { add(.caution, "High sugar, \(n(item.sugarG)) g") }
    }

    // ckd protein
    if has("ckd") && item.proteinG > 30 {
      add(.caution, "High protein for a kidney diet, \(n(item.proteinG)) g")
    }

    // calories
    let total = consumed.kcal + item.kcal
    if total > dailyGoalKcal {
      let sev: Severity = has("weight_loss") && total > dailyGoalKcal * 1.1 ? .bad : .caution
      add(sev, "Puts you \(n(total - dailyGoalKcal)) kcal over today's goal")
    }

    // positives
    if has("bodybuilding", "endurance") && !has("ckd") && item.kcal > 0 && item.proteinG * 100 / item.kcal >= 10 {
      add(.good, "Great protein source")
    }
    if has("endurance") && item.kcal > 0 && item.carbsG * 4 / item.kcal >= 0.5 {
      add(.good, "Good carb fuel")
    }
    if item.fiberG >= 5 { add(.good, "Good source of fiber") }

    // stable sort by severity (index tiebreak), cap at 2
    let sorted = out.enumerated().sorted { a, b in
      a.element.severity != b.element.severity ? a.element.severity < b.element.severity : a.offset < b.offset
    }
    let level: VerdictLevel = out.contains { $0.severity == .bad } ? .notRecommended
      : out.contains { $0.severity == .caution } ? .moderation : .goodFit
    return Verdict(level: level, reasons: sorted.prefix(2).map { $0.element })
  }
}

extension Nutrients {
  /// For a food logged earlier: its entry keeps 0 but not that the database listed nothing. Hardly any food with
  /// calories has exactly 0 mg of sodium, so warning about those few is better than calling an unknown one a good fit.
  public var likelyMissing: [String] {
    (sodiumMg <= 0 && kcal > 20 ? ["sodium"] : []) + (carbsLookMissing ? ["carbs"] : [])
  }

  /// No carbs, yet more calories than its protein and fat explain: a quick entry with only the calories filled in, say.
  /// Someone may dose insulin by a meal's carbs, so such a 0 must not be shown as one.
  public var carbsLookMissing: Bool { carbsG <= 0 && kcal > 4 * proteinG + 9 * fatG + 20 }
}

/// Nutrients a food's database entry leaves out. They count as 0, so a "Good fit" can be wrong.
public enum MissingNutrients {
  /// Nil when nothing is missing.
  public static func note(_ names: [String]) -> String? {
    var seen = Set<String>()
    let unique = names.filter { seen.insert($0).inserted }
    guard let last = unique.last else { return nil }
    let list = unique.count == 1 ? last : unique.dropLast().joined(separator: ", ") + " or " + last
    return "No \(list) listed for this food, so check the label if it has one."
  }
}
