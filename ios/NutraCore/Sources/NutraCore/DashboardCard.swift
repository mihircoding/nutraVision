import Foundation

/// The dashboard's cards that a person can put in order or hide. The calorie ring and safety warnings aren't among
/// them: those always show.
public enum DashboardCard: String, CaseIterable, Sendable, Identifiable {
  case checkIn = "check_in"
  case nutrients, meals, vitals, symptoms, fluids, weight, activity, streak

  public var id: String { rawValue }

  public var title: String {
    switch self {
    case .checkIn: return "Daily check-in"
    case .nutrients: return "Nutrients"
    case .meals: return "Meal goals"
    case .vitals: return "Blood pressure and sugar"
    case .symptoms: return "Symptoms"
    case .fluids: return "Water & fluids"
    case .weight: return "Weight"
    case .activity: return "Exercise and steps"
    case .streak: return "Logging streak"
    }
  }

  /// What the person already logs or set up, which earns a card its place without a condition that calls for it.
  public struct Uses: Sendable {
    public var vitals = false
    public var symptoms = false
    public var fluidLimit = false
    public var mealGoals = false
    public init() {}
  }

  /// A short dashboard: what matters for the person's conditions, and the rest a tap away.
  public static func recommended(conditions: [String], uses: Uses = Uses()) -> [DashboardCard] {
    let ids = Set(conditions)
    func has(_ list: String...) -> Bool { !ids.isDisjoint(with: list) }
    var out: [DashboardCard] = [.checkIn]
    if uses.vitals || has("t1_diabetes", "t2_diabetes", "hypertension", "heart_disease", "ckd", "pregnancy") { out.append(.vitals) }
    if uses.symptoms || has("ibs", "ibd", "celiac", "eoe") { out.append(.symptoms) }
    out.append(.nutrients)
    if uses.mealGoals { out.append(.meals) }
    let fluidsFirst = uses.fluidLimit || has("ckd", "heart_disease", "liver")
    if fluidsFirst { out.append(.fluids) }
    if has("bodybuilding", "endurance") { out.append(.activity) }
    // Weight is a doctor's matter in pregnancy; the card can still be added.
    if !has("pregnancy") { out.append(.weight) }
    if !fluidsFirst { out.append(.fluids) }
    return out
  }

  /// Cards that stay whatever was chosen: a limit from the care team must not go out of sight.
  public static func required(uses: Uses) -> [DashboardCard] { uses.fluidLimit ? [.fluids] : [] }

  /// `saved` is the person's own choice as `encode` wrote it, "" when they made none.
  public static func shown(saved: String, conditions: [String], uses: Uses = Uses()) -> [DashboardCard] {
    guard !saved.isEmpty else { return recommended(conditions: conditions, uses: uses) }
    var seen = Set<DashboardCard>()
    let chosen = saved.split(separator: ",").compactMap { DashboardCard(rawValue: String($0)) }.filter { seen.insert($0).inserted }
    return chosen + required(uses: uses).filter { !chosen.contains($0) }
  }

  /// "none" for an empty dashboard, which isn't the same as no choice.
  public static func encode(_ cards: [DashboardCard]) -> String {
    cards.isEmpty ? "none" : cards.map(\.rawValue).joined(separator: ",")
  }
}
