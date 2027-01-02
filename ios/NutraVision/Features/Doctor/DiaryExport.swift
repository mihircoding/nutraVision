import Foundation
import NutraCore
import SwiftUI

/// A patient's food log or readings as a CSV file, to open in a spreadsheet or attach to a chart note.
@MainActor
enum DiaryExport {
    static let days = 30

    /// Fetches the last `days` days of `patient`'s food log and writes it to a temporary .csv file.
    static func foodFile(for patient: ProfileRow) async throws -> URL {
        if let file = try await foodFileIfAny(for: patient, days: days) { return file }
        return try write(CSV.document(header: header, rows: []), patient: patient, marker: foodMarker)
    }

    /// Nil when nothing was logged in those days.
    static func foodFileIfAny(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        let logs = try await Backend.shared.foodLogs(userId: patient.id, from: from, to: end)
        guard !logs.isEmpty else { return nil }
        return try write(CSV.document(header: header, rows: logs.map(row)), patient: patient, marker: foodMarker)
    }

    /// The same days of blood pressure, blood sugar, symptoms and drinks: one row per entry, oldest first.
    static func readingsFile(for patient: ProfileRow) async throws -> URL {
        guard let file = try await readingsFileIfAny(for: patient, days: days) else {
            throw BackendError.message("There are no readings, symptoms or drinks in the last \(days) days.")
        }
        return file
    }

    /// Nil when there is nothing in those days.
    static func readingsFileIfAny(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        async let vitals = Backend.shared.vitals(userId: patient.id, from: from, to: end)
        async let symptoms = Backend.shared.symptoms(userId: patient.id, from: from, to: end)
        async let fluids = Backend.shared.fluids(userId: patient.id, from: from, to: end)
        var entries: [(time: Date, cells: [String])] = []
        for v in try await vitals {
            let origin: String? = v.source == .healthkit ? "From Apple Health: \(v.sourceName ?? "unknown app")" : nil
            func detail(_ text: String?) -> String { CSV.text([text, origin].compactMap { $0 }.joined(separator: "; ")) }
            if let systolic = v.systolic, let diastolic = v.diastolic {
                entries.append((v.measuredAt, ["Blood pressure", "\(systolic)/\(diastolic)", "mmHg",
                                               detail(v.pulse.map { "Pulse \($0)" }), CSV.text(v.note ?? "")]))
            } else if let glucose = v.glucoseMgDl {
                entries.append((v.measuredAt, ["Blood sugar", number(glucose, 0), "mg/dL (\(number(glucose / 18, 1)) mmol/L)",
                                               detail(v.glucoseContext?.title), CSV.text(v.note ?? "")]))
            }
        }
        for s in try await symptoms {
            let detail = s.symptoms.map(\.title) + (s.bristol.map { ["Stool \(BristolScale.title($0).lowercased())"] } ?? [])
            entries.append((s.loggedAt, ["Symptoms", "\(s.severity)", "of 10", detail.joined(separator: "; "), CSV.text(s.note ?? "")]))
        }
        for f in try await fluids {
            entries.append((f.loggedAt, ["Drink", number(f.ml, 0), "ml", "", ""]))
        }
        guard !entries.isEmpty else { return nil }
        let rows: [[String]] = entries.sorted { $0.time < $1.time }.map { entry in
            [DayKey.key(for: entry.time), timeFormat.string(from: entry.time)] + entry.cells
        }
        let titles = ["date", "time (\(TimeZone.current.identifier))", "type", "value", "unit", "detail", "note"]
        return try write(CSV.document(header: titles, rows: rows), patient: patient, marker: readingsMarker)
    }

    /// Every weigh-in, in both units. Nil when there are none.
    static func weightsFile(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        let rows = try await Backend.shared.weights(userId: patient.id, from: from, to: end).map { w in
            stamp(w.measuredAt) + [number(w.weightKg, 2), number(WeightUnit.lb.value(fromKg: w.weightKg), 1), w.source.rawValue]
        }
        guard !rows.isEmpty else { return nil }
        return try write(CSV.document(header: stampHeader + ["weight_kg", "weight_lb", "source"], rows: rows),
                         patient: patient, marker: weightsMarker)
    }

    /// Nil when there are none.
    static func workoutsFile(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        let rows = try await Backend.shared.workouts(userId: patient.id, from: from, to: end).map { w in
            stamp(w.startedAt) + [w.kind.title, number(w.durationMin, 0), number(w.kcal, 0), w.distanceKm.map { number($0, 2) } ?? "",
                                  CSV.text(w.notes ?? ""), w.source.rawValue]
        }
        guard !rows.isEmpty else { return nil }
        return try write(CSV.document(header: stampHeader + ["type", "minutes", "kcal", "distance_km", "notes", "source"], rows: rows),
                         patient: patient, marker: workoutsMarker)
    }

    /// Nil when there are none, or the server doesn't have measurements yet (migration 0015).
    static func measurementsFile(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        let found: [ExportedMeasurement] = try await ifAvailable {
            try await Backend.shared.allRows("body_measurements", by: "measured_at", userId: patient.id, from: from, to: end)
        }
        guard !found.isEmpty else { return nil }
        let rows = found.map { m in
            stamp(m.measured_at) + [m.kind.replacingOccurrences(of: "_", with: " "), number(m.value, 1), m.kind == "body_fat" ? "%" : "cm"]
        }
        return try write(CSV.document(header: stampHeader + ["measurement", "value", "unit"], rows: rows),
                         patient: patient, marker: measurementsMarker)
    }

    /// Nil when there are none, or the server doesn't have fasts yet (migration 0015).
    static func fastsFile(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        let found: [ExportedFast] = try await ifAvailable {
            try await Backend.shared.allRows("fasts", by: "started_at", userId: patient.id, from: from, to: end)
        }
        guard !found.isEmpty else { return nil }
        let rows = found.map { f in stamp(f.started_at) + ["\(f.fast_hours)"] + (f.ended_at.map(stamp) ?? ["", ""]) }
        let header = ["start_date", "start_\(stampHeader[1])", "planned_hours", "end_date", "end_time"]
        return try write(CSV.document(header: header, rows: rows), patient: patient, marker: fastsMarker)
    }

    /// What was planned in those days and for the year ahead. Nil when nothing was, or before migration 0014.
    static func planFile(for patient: ProfileRow, days: Int) async throws -> URL? {
        let (from, end) = period(days)
        let last = Calendar.current.date(byAdding: .year, value: 1, to: end) ?? end
        let found: [MealPlanEntry] = try await ifAvailable {
            try await Backend.shared.allRows("meal_plan_entries", by: "day", userId: patient.id, from: DayKey.key(for: from), to: DayKey.key(for: last))
        }
        guard !found.isEmpty else { return nil }
        let rows = found.map { p in
            [p.day, p.meal.title, CSV.text(p.name), number(p.servings, 2), p.nutrition.map { number($0.kcal, 0) } ?? "", p.eaten ? "yes" : "no"]
        }
        return try write(CSV.document(header: ["date", "meal", "food", "servings", "kcal", "eaten"], rows: rows), patient: patient, marker: planMarker)
    }

    /// Favorites, saved meals and own recipes, one row per food in them. Nil when there are none, or before migration 0013.
    static func savedFoodsFile(for patient: ProfileRow) async throws -> URL? {
        let favorites = try await ifAvailable { try await Backend.shared.favoriteFoods() }
        let meals = try await ifAvailable { try await Backend.shared.savedMeals() }
        func cells(_ food: SavedFood) -> [String] {
            let n = food.total
            return [CSV.text(food.name), CSV.text(food.brand ?? ""), CSV.text(food.servingDesc), number(food.servings, 2), number(n.kcal, 0),
                    number(n.proteinG, 1), number(n.carbsG, 1), number(n.fatG, 1), number(n.sodiumMg, 0), number(n.fiberG, 1)]
        }
        var rows = favorites.map { ["favorite", "", ""] + cells($0.food) + ["", ""] }
        for meal in meals {
            let source = [CSV.text(meal.sourceUrl ?? ""), CSV.text((meal.notCounted ?? []).joined(separator: "; "))]
            rows += meal.items.map { [meal.kind.rawValue, CSV.text(meal.name), number(meal.servings, 2)] + cells($0) + source }
        }
        guard !rows.isEmpty else { return nil }
        let header = ["kind", "meal_or_recipe", "makes_servings", "food", "brand", "serving", "servings", "kcal", "protein_g", "carbs_g",
                      "fat_g", "sodium_mg", "fiber_g", "source_link", "not_counted"]
        return try write(CSV.document(header: header, rows: rows), patient: patient, marker: savedFoodsMarker)
    }

    private static func ifAvailable<Row>(_ fetch: () async throws -> [Row]) async throws -> [Row] {
        do { return try await fetch() } catch BackendError.notAvailable { return [] }
    }

    private static var stampHeader: [String] { ["date", "time (\(TimeZone.current.identifier))"] }

    private static func stamp(_ date: Date) -> [String] { [DayKey.key(for: date), timeFormat.string(from: date)] }

    /// The visit summary as a one-page PDF.
    static func summaryFile(_ report: VisitReport, patient: ProfileRow) throws -> URL {
        try write(report.pdf(), patient: patient, marker: summaryMarker, type: "pdf")
    }

    /// The last `days` days, today included.
    private static func period(_ days: Int) -> (from: Date, end: Date) {
        let end = Backend.dayInterval(Date()).end
        return (Calendar.current.date(byAdding: .day, value: -days, to: end) ?? end, end)
    }

    private static func write(_ csv: String, patient: ProfileRow, marker: String) throws -> URL {
        try write(Data(csv.utf8), patient: patient, marker: marker, type: "csv")
    }

    private static func write(_ data: Data, patient: ProfileRow, marker: String, type: String) throws -> URL {
        try Task.checkCancellation()
        let name = (patient.fullName.isEmpty ? "patient" : patient.fullName)
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(name)\(marker)\(DayKey.key(for: Date())).\(type)")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    private static let foodMarker = "-food-log-"
    private static let readingsMarker = "-readings-"
    private static let summaryMarker = "-visit-summary-"
    private static let weightsMarker = "-weights-"
    private static let workoutsMarker = "-workouts-"
    private static let measurementsMarker = "-measurements-"
    private static let fastsMarker = "-fasts-"
    private static let planMarker = "-meal-plan-"
    private static let savedFoodsMarker = "-saved-foods-"

    /// Deletes exported files, so copies of health data don't stay on the phone.
    static func removeFiles() {
        let folder = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let markers = ["monthly-review-", foodMarker, readingsMarker, summaryMarker, weightsMarker, workoutsMarker, measurementsMarker, fastsMarker, planMarker,
                       savedFoodsMarker]
        for file in files where ["csv", "pdf"].contains(file.pathExtension)
            && markers.contains(where: { file.lastPathComponent.contains($0) }) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private static let header = ["date", "time (\(TimeZone.current.identifier))", "meal", "food", "brand", "serving", "servings",
                                 "kcal", "protein_g", "carbs_g", "fat_g", "sat_fat_g", "sodium_mg", "fiber_g", "sugar_g",
                                 "potassium_mg", "phosphorus_mg"]

    /// 24-hour "HH:mm" in the device's time zone, whatever the user's 12/24-hour setting.
    private static let timeFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    private static func row(_ log: FoodLogRow) -> [String] {
        let n = log.total
        return [DayKey.key(for: log.loggedAt), timeFormat.string(from: log.loggedAt), log.meal.title,
                CSV.text(log.name), CSV.text(log.brand ?? ""), CSV.text(log.servingDesc),
                number(log.servings, 2), number(n.kcal, 0), number(n.proteinG, 1), number(n.carbsG, 1), number(n.fatG, 1),
                number(n.satFatG, 1), number(n.sodiumMg, 0), number(n.fiberG, 1), number(n.sugarG, 1),
                // Empty, not 0, when the food doesn't list it.
                n.potassiumMg.map { number($0, 0) } ?? "", n.phosphorusMg.map { number($0, 0) } ?? ""]
    }

    /// Fixed "." decimal separator whatever the locale, so spreadsheets parse it.
    private static func number(_ value: Double, _ digits: Int) -> String {
        String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

/// The columns of `body_measurements` and `fasts` that are exported.
private struct ExportedMeasurement: Decodable, Sendable {
    let measured_at: Date
    let kind: String
    let value: Double
}

private struct ExportedFast: Decodable, Sendable {
    let started_at: Date
    let fast_hours: Int
    let ended_at: Date?
}

struct ExportFile: Identifiable {
    let url: URL
    var id: URL { url }
}

/// The system share sheet. A ShareLink would need the file, a copy of the patient's log, before anyone asks for it.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
