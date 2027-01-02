import Foundation

public enum ImportDuplicates {
    /// The entries that aren't in the diary yet. Two equal coffees in the file stay two, unless the diary has one already:
    /// each entry there matches one in the file.
    public static func new<Entry, Key: Hashable>(_ entries: [Entry], existing: [Key], key: (Entry) -> Key) -> [Entry] {
        var left = existing.reduce(into: [Key: Int]()) { $0[$1, default: 0] += 1 }
        return entries.filter { entry in
            let key = key(entry)
            guard let count = left[key], count > 0 else { return true }
            left[key] = count - 1
            return false
        }
    }

    public static func foodKey(at: Date, meal: Meal, name: String, kcal: Double, calendar: Calendar = .current) -> String {
        "\(DayKey.key(for: at, calendar: calendar))|\(meal.rawValue)|\(name.lowercased())|\(Int(kcal.rounded()))"
    }

    /// One decimal: a weight that was converted from pounds and back is still the same one.
    public static func weightKey(at: Date, kg: Double, calendar: Calendar = .current) -> String {
        "\(DayKey.key(for: at, calendar: calendar))|\(Int((kg * 10).rounded()))"
    }

    public static func workoutKey(at: Date, kind: ExerciseKind, minutes: Double, calendar: Calendar = .current) -> String {
        "\(DayKey.key(for: at, calendar: calendar))|\(kind.rawValue)|\(Int(minutes.rounded()))"
    }
}
