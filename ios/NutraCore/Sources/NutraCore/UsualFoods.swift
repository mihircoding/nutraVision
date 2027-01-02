import Foundation

/// Tells whether two entries are the same food, whatever the capitals: its name and brand.
public enum FoodKey {
  public static func of(name: String, brand: String?) -> String {
    func clean(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    return clean(name) + "\u{1F}" + clean(brand ?? "")
  }
}

/// Puts the foods someone usually has at this meal first, so most days need no search.
public enum UsualFoods {
  /// One diary entry.
  public struct Entry: Sendable {
    public let id: UUID
    public let key: String
    public let meal: Meal
    public let date: Date

    public init(id: UUID, key: String, meal: Meal, date: Date) {
      self.id = id
      self.key = key
      self.meal = meal
      self.date = date
    }
  }

  static let days = 60
  static let mostUsual = 10

  /// `usual`: eaten at this meal on two or more days of the last 60, most often first. `recent`: every other food, the
  /// last eaten first. Each food comes once, as the id of its latest entry (at this meal, for a usual one), which has the
  /// portion to offer.
  public static func rank(_ entries: [Entry], for meal: Meal, now: Date = Date(),
                          calendar: Calendar = .current) -> (usual: [UUID], recent: [UUID]) {
    let newestFirst = entries.sorted { $0.date > $1.date }
    let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
    var eaten: [String: (latest: Entry, days: Set<Date>)] = [:]
    for entry in newestFirst where entry.meal == meal && entry.date >= start {
      eaten[entry.key, default: (entry, [])].days.insert(calendar.startOfDay(for: entry.date))
    }
    let usual = eaten.values.filter { $0.days.count >= 2 }
      .sorted { ($0.days.count, $0.latest.date) > ($1.days.count, $1.latest.date) }
      .prefix(mostUsual).map(\.latest)
    var seen = Set(usual.map(\.key))
    return (usual.map(\.id), newestFirst.filter { seen.insert($0.key).inserted }.map(\.id))
  }
}

extension Sequence where Element == Nutrients {
  /// For foods that become one, like a recipe. `sum()` counts the potassium of the foods that list it, and a caller can
  /// say how many don't; one food can't, so here a mineral that any of them leaves out is unknown.
  public func completeSum() -> Nutrients {
    let foods = Array(self)
    var total = foods.sum()
    if foods.contains(where: { $0.potassiumMg == nil }) { total.potassiumMg = nil }
    if foods.contains(where: { $0.phosphorusMg == nil }) { total.phosphorusMg = nil }
    return total
  }
}
