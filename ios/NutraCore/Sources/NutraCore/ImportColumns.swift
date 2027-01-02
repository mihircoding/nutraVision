import Foundation

/// What a file from another app holds.
public enum ImportKind: String, CaseIterable, Identifiable, Sendable {
    case food, weight, exercise
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .food: return "Food"
        case .weight: return "Weight"
        case .exercise: return "Exercise"
        }
    }

    public var fields: [ImportField] {
        switch self {
        case .food: return [.date, .time, .meal, .name, .brand, .serving, .kcal, .protein, .carbs, .fat, .satFat, .sodium,
                            .fiber, .sugar, .potassium, .phosphorus]
        case .weight: return [.date, .time, .weight]
        case .exercise: return [.date, .time, .name, .minutes, .kcal, .distance, .notes]
        }
    }

    public var required: [ImportField] {
        switch self {
        case .food: return [.date, .kcal]
        case .weight: return [.date, .weight]
        case .exercise: return [.date, .minutes]
        }
    }
}

public enum ImportField: String, CaseIterable, Identifiable, Sendable {
    case date, time, meal, name, brand, serving, kcal, protein, carbs, fat, satFat, sodium, fiber, sugar, potassium, phosphorus
    case weight, minutes, distance, notes
    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .date: return "Date"
        case .time: return "Time"
        case .meal: return "Meal"
        case .name: return "Name"
        case .brand: return "Brand"
        case .serving: return "Serving"
        case .kcal: return "Calories"
        case .protein: return "Protein"
        case .carbs: return "Carbs"
        case .fat: return "Fat"
        case .satFat: return "Saturated fat"
        case .sodium: return "Sodium"
        case .fiber: return "Fiber"
        case .sugar: return "Sugar"
        case .potassium: return "Potassium"
        case .phosphorus: return "Phosphorus"
        case .weight: return "Weight"
        case .minutes: return "Minutes"
        case .distance: return "Distance"
        case .notes: return "Notes"
        }
    }

    /// Column names that mean this field, without units, lowercase.
    private var names: [String] {
        switch self {
        case .date: return ["date", "day", "datetime", "date time", "timestamp", "logged at", "start", "start time", "datum", "fecha"]
        case .time: return ["time", "hour"]
        case .meal: return ["meal", "meal type", "meal name", "group"]
        case .name: return ["name", "food", "food name", "item", "description", "exercise", "exercise name", "activity", "workout",
                            "workout type"]
        case .brand: return ["brand"]
        case .serving: return ["serving", "serving size", "amount", "quantity", "portion"]
        case .kcal: return ["calories", "kcal", "energy", "exercise calories", "calories burned", "energy burned", "kilojoules"]
        case .protein: return ["protein", "proteins"]
        case .carbs: return ["carbohydrates", "carbs", "carbohydrate", "total carbohydrate", "total carbohydrates", "carb"]
        case .fat: return ["fat", "total fat", "fats"]
        case .satFat: return ["saturated fat", "sat fat", "saturated", "saturates", "saturated fats"]
        case .sodium: return ["sodium"]
        case .fiber: return ["fiber", "fibre", "dietary fiber"]
        case .sugar: return ["sugar", "sugars", "total sugars"]
        case .potassium: return ["potassium"]
        case .phosphorus: return ["phosphorus"]
        case .weight: return ["weight", "body weight", "bodyweight", "body mass"]
        case .minutes: return ["exercise minutes", "minutes", "duration", "duration minutes", "exercise duration", "moving time"]
        case .distance: return ["distance"]
        case .notes: return ["notes", "note", "comment", "comments"]
        }
    }

    /// The columns that look like each field. Each column is used once.
    public static func guess(header: [String]) -> [ImportField: Int] {
        let columns = header.map { ColumnName($0).name }
        var found: [ImportField: Int] = [:]
        for field in allCases {
            for name in field.names {
                if let i = columns.firstIndex(of: name), !found.values.contains(i) {
                    found[field] = i
                    break
                }
            }
        }
        return found
    }
}

/// "Carbohydrates (g)" or "protein_g": a name and perhaps a unit.
struct ColumnName {
    let name: String
    let unit: String?

    private static let units: Set<String> = ["g", "mg", "kg", "lb", "lbs", "kcal", "kj", "km", "mi", "miles", "min", "mins", "h", "hours",
                                             "ml", "cal", "s", "sec", "seconds", "pounds", "kilograms", "kilojoules", "m", "mcg"]

    init(_ header: String) {
        let plain = header.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}'"))
        let words = plain.components(separatedBy: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789").inverted)
            .filter { !$0.isEmpty }
        if let open = plain.firstIndex(where: { "([".contains($0) }), open > plain.startIndex {
            name = plain[..<open].components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
            let inside = plain[open...].filter(\.isLetter)
            unit = Self.units.contains(inside) ? inside : nil
        } else if words.count > 1, let last = words.last, Self.units.contains(last) {
            name = words.dropLast().joined(separator: " ")
            unit = last
        } else {
            name = words.joined(separator: " ")
            unit = name == "kilojoules" ? "kj" : nil
        }
    }

    var isPounds: Bool? {
        switch unit {
        case "lb", "lbs", "pounds": return true
        case "kg", "kilograms": return false
        default: return nil
        }
    }
}
