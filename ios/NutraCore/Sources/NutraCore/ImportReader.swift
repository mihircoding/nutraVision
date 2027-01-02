import Foundation

public struct ImportedFood: Equatable, Sendable {
    public var at: Date
    public var meal: Meal
    public var name: String
    public var brand: String?
    public var serving: String
    public var nutrients: Nutrients
}

public struct ImportedWeight: Equatable, Sendable {
    public var at: Date
    public var kg: Double
}

public struct ImportedWorkout: Equatable, Sendable {
    public var at: Date
    public var kind: ExerciseKind
    public var minutes: Double
    public var kcal: Double
    public var distanceKm: Double?
    public var notes: String?
}

/// Turns the rows of another app's file into diary entries. Anything doubtful is left out and counted, never guessed.
public struct ImportReader: Sendable {
    public var kind: ImportKind
    public var columns: [ImportField: Int]
    public var dateOrder: DateOrder
    /// For a weight column that doesn't say its unit.
    public var weightUnit: WeightUnit

    public struct Result: Equatable, Sendable {
        public var foods: [ImportedFood] = []
        public var weights: [ImportedWeight] = []
        public var workouts: [ImportedWorkout] = []
        /// Rows left out, by reason.
        public var skipped: [String: [Int]] = [:]

        public var count: Int { foods.count + weights.count + workouts.count }
        public var dates: [Date] { foods.map(\.at) + weights.map(\.at) + workouts.map(\.at) }
        public var skippedCount: Int { skipped.values.reduce(0) { $0 + $1.count } }
    }

    public init(kind: ImportKind, columns: [ImportField: Int], dateOrder: DateOrder, weightUnit: WeightUnit) {
        self.kind = kind
        self.columns = columns
        self.dateOrder = dateOrder
        self.weightUnit = weightUnit
    }

    /// The best guess for a file; the person can change all of it.
    public init(guessing table: CSVTable, weightUnit: WeightUnit) {
        let all = ImportField.guess(header: table.header)
        // A list of sets and repetitions can have a weight column too, and a food list never has minutes.
        if all[.minutes] != nil || table.header.contains(where: { ColumnName($0).name.hasPrefix("exercise") }) {
            kind = .exercise
        } else if all[.weight] != nil, all[.meal] == nil, all[.protein] == nil {
            kind = .weight
        } else {
            kind = .food
        }
        columns = all.filter { [kind] in kind.fields.contains($0.key) }
        self.weightUnit = weightUnit
        dateOrder = .localDefault
        dateOrder = DateOrder.detect(Self.dates(table, columns[.date])) ?? .localDefault
    }

    public var missing: [ImportField] { kind.required.filter { columns[$0] == nil } }

    /// The dates could be read either way, so the person should check them.
    public func datesAreAmbiguous(in table: CSVTable) -> Bool {
        let dates = Self.dates(table, columns[.date])
        return DateOrder.isNeeded(dates) && DateOrder.detect(dates) == nil
    }

    /// False when the file says kg or lb itself.
    public func needsWeightUnit(in table: CSVTable) -> Bool {
        kind == .weight && columns[.weight].map { ColumnName(table.header[$0]).isPounds == nil } ?? false
    }

    private static func dates(_ table: CSVTable, _ column: Int?) -> [String] {
        table.rows.lazy.map { table.cell(column, in: $0) }.filter { !$0.isEmpty }
    }

    // MARK: Reading

    public func read(_ table: CSVTable, now: Date = Date(), calendar: Calendar = .current) -> Result {
        var result = Result()
        guard missing.isEmpty else { return result }
        let row = RowReader(table: table, columns: columns)
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        let start = calendar.date(from: DateComponents(year: 2_000)) ?? .distantPast
        for line in table.rows {
            func skip(_ reason: String) { result.skipped[reason, default: []].append(line.line) }
            guard let (date, hasTime) = ImportDate.parse(row.text(.date, line), time: row.text(.time, line), order: dateOrder,
                                                         calendar: calendar) else {
                skip("No date we could read")
                continue
            }
            guard start <= date, date < end else {
                skip("The date is in the future or before 2000")
                continue
            }
            switch kind {
            case .food:
                guard let kcal = row.amount(.kcal, line, in: NumberInput.kcal) else {
                    skip("No calories we could read")
                    continue
                }
                guard let nutrients = row.nutrients(kcal: kcal, line) else {
                    skip("A nutrient isn't a possible number")
                    continue
                }
                guard nutrients != Nutrients(kcal: 0, potassiumMg: nutrients.potassiumMg, phosphorusMg: nutrients.phosphorusMg)
                        || !row.text(.name, line).isEmpty else {
                    skip("Nothing was eaten")
                    continue
                }
                result.foods.append(food(row, line, date, hasTime, nutrients, calendar))
            case .weight:
                let text = row.text(.weight, line)
                guard !text.isEmpty else {
                    skip("No weight on that day")  // files with several measurements leave cells empty
                    continue
                }
                let pounds = ColumnName(text).isPounds ?? row.unit(.weight).isPounds ?? (weightUnit == .lb)
                guard let value = row.number(.weight, line), case let kg = (pounds ? WeightUnit.lb : .kg).kg(from: value),
                      NumberInput.bodyWeightKg.contains(kg) else {
                    skip("The weight isn't possible")
                    continue
                }
                result.weights.append(ImportedWeight(at: date, kg: kg))
            case .exercise:
                let name = row.text(.name, line)
                // Step counters' corrections to a daily goal aren't workouts, and can be negative.
                guard !name.lowercased().contains("calorie adjustment") else {
                    skip("A step counter's adjustment, not a workout")
                    continue
                }
                guard let minutes = row.minutes(line), minutes > 0, NumberInput.minutes.contains(minutes) else {
                    skip("No duration")
                    continue
                }
                let kind = ExerciseKind.named(name)
                guard let kcal = row.text(.kcal, line).isEmpty ? 0 : row.amount(.kcal, line, in: NumberInput.kcal) else {
                    skip("The calories aren't possible")
                    continue
                }
                let miles = ["mi", "miles"].contains(row.unit(.distance).unit ?? "")
                let meters = row.unit(.distance).unit == "m"
                let distance = row.number(.distance, line).map { miles ? $0 * 1.609344 : meters ? $0 / 1_000 : $0 }
                let notes = [name, row.text(.notes, line)].filter { !$0.isEmpty && $0.lowercased() != kind.title.lowercased() }
                result.workouts.append(ImportedWorkout(
                    at: date, kind: kind, minutes: minutes, kcal: kcal,
                    distanceKm: distance.flatMap { $0 > 0 && NumberInput.kilometers.contains($0) ? $0 : nil },
                    notes: notes.isEmpty ? nil : String(notes.joined(separator: ". ").prefix(500))))
            }
        }
        return result
    }

    private func food(_ row: RowReader, _ line: CSVTable.Row, _ date: Date, _ hasTime: Bool, _ nutrients: Nutrients,
                      _ calendar: Calendar) -> ImportedFood {
        let mealName = row.text(.meal, line)
        let known = Self.meal(mealName)
        let meal = known ?? (mealName.isEmpty && hasTime ? MealSlot.meal(at: date, calendar: calendar) : .snack)
        var name = row.text(.name, line)
        // Some apps export one line per meal, without the foods.
        if name.isEmpty { name = "Imported \(known == nil && !mealName.isEmpty ? mealName : meal.title.lowercased())" }
        let brand = row.text(.brand, line), serving = row.text(.serving, line)
        return ImportedFood(at: date, meal: meal, name: String(name.prefix(200)), brand: brand.isEmpty ? nil : String(brand.prefix(200)),
                            serving: serving.isEmpty ? "1 serving" : String(serving.prefix(200)), nutrients: nutrients)
    }

    private static func meal(_ text: String) -> Meal? {
        let text = text.lowercased()
        if text.contains("breakfast") { return .breakfast }
        if text.contains("lunch") { return .lunch }
        if text.contains("dinner") || text.contains("supper") { return .dinner }
        return text.contains("snack") ? .snack : nil
    }
}

extension ExerciseKind {
    /// The kind another app's name for a workout means.
    static func named(_ name: String) -> ExerciseKind {
        let name = name.lowercased()
        let words: [(String, ExerciseKind)] = [
            ("hiit", .hiit), ("interval", .hiit), ("yoga", .yoga), ("swim", .swimming), ("bicycl", .cycling), ("cycling", .cycling),
            ("biking", .cycling), ("bike", .cycling), ("walk", .walking), ("hik", .walking), ("running", .running), ("run", .running),
            ("jog", .running), ("strength", .strength), ("weight", .strength), ("lifting", .strength),
        ]
        return words.first { name.contains($0.0) }?.1 ?? .other
    }
}

/// Reads one row's cells by field.
private struct RowReader {
    let table: CSVTable
    let columns: [ImportField: Int]
    private let units: [ImportField: ColumnName]

    init(table: CSVTable, columns: [ImportField: Int]) {
        self.table = table
        self.columns = columns
        units = columns.compactMapValues { table.header.indices.contains($0) ? ColumnName(table.header[$0]) : nil }
    }

    func text(_ field: ImportField, _ row: CSVTable.Row) -> String { table.cell(columns[field], in: row) }

    func unit(_ field: ImportField) -> ColumnName { units[field] ?? ColumnName("") }

    /// "1,234.5", "1.234,5", "12,5" or "180 lb". Nil when it isn't a number.
    func number(_ field: ImportField, _ row: CSVTable.Row) -> Double? {
        Self.number(text(field, row), decimalComma: table.decimalComma)
    }

    static func number(_ text: String, decimalComma: Bool) -> Double? {
        var digits = text.prefix { $0.isNumber || ".,- \u{A0}\u{202F}'".contains($0) }.filter { !" \u{A0}\u{202F}'".contains($0) }
        let commas = digits.filter { $0 == "," }.count
        if decimalComma || (commas == 1 && digits.contains(".") && digits.lastIndex(of: ",")! > digits.lastIndex(of: ".")!) {
            digits = digits.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
        } else if commas > 1 || digits.contains(".") || (commas == 1 && digits.split(separator: ",").last?.count == 3) {
            digits = digits.replacingOccurrences(of: ",", with: "")
        } else {
            digits = digits.replacingOccurrences(of: ",", with: ".")
        }
        return Double(digits).flatMap { $0.isFinite ? $0 : nil }
    }

    /// A number in the field's own unit: kcal, g or mg. Nil when it's missing, or outside `range`.
    func amount(_ field: ImportField, _ row: CSVTable.Row, in range: ClosedRange<Double>) -> Double? {
        guard var value = number(field, row) else { return nil }
        let unit = unit(field).unit
        switch field {
        case .kcal: if unit == "kj" || unit == "kilojoules" { value /= 4.184 }
        case .sodium, .potassium, .phosphorus: if unit == "g" { value *= 1_000 }
        default: if unit == "mg" { value /= 1_000 }
        }
        return range.contains(value) ? value : nil
    }

    /// Nil when a cell holds something that can't be right. An empty cell counts as 0, or as unknown for minerals.
    func nutrients(kcal: Double, _ row: CSVTable.Row) -> Nutrients? {
        var out = Nutrients(kcal: kcal)
        let grams: [(ImportField, WritableKeyPath<Nutrients, Double>)] = [
            (.protein, \.proteinG), (.carbs, \.carbsG), (.fat, \.fatG), (.satFat, \.satFatG), (.fiber, \.fiberG), (.sugar, \.sugarG),
            (.sodium, \.sodiumMg),
        ]
        for (field, path) in grams where !isEmpty(field, row) {
            guard let value = amount(field, row, in: field == .sodium ? NumberInput.milligrams : NumberInput.grams) else { return nil }
            out[keyPath: path] = value
        }
        for (field, path) in [(ImportField.potassium, \Nutrients.potassiumMg), (.phosphorus, \.phosphorusMg)] where !isEmpty(field, row) {
            guard let value = amount(field, row, in: NumberInput.milligrams) else { return nil }
            out[keyPath: path] = value
        }
        return out
    }

    private func isEmpty(_ field: ImportField, _ row: CSVTable.Row) -> Bool { ["", "-", "--"].contains(text(field, row)) }

    /// "45", "45 min", "1:15:00" or "0:45" (hours first).
    func minutes(_ row: CSVTable.Row) -> Double? {
        let text = text(.minutes, row)
        if text.contains(":") {
            let parts = text.split(separator: ":").map { Double($0) }
            guard parts.count <= 3, !parts.contains(nil) else { return nil }
            return zip(parts.compactMap { $0 }, [60, 1, 1 / 60.0]).reduce(0) { $0 + $1.0 * $1.1 }
        }
        guard let value = number(.minutes, row) else { return nil }
        switch unit(.minutes).unit {
        case "h", "hours": return value * 60
        case "s", "sec", "seconds": return value / 60
        default: return value
        }
    }
}
