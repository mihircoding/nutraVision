import Foundation
import NutraCore
import SwiftUI

/// A patient's food log or readings as a CSV file, to open in a spreadsheet or attach to a chart note.
@MainActor
enum DiaryExport {
    static let days = 30

    /// Fetches the last `days` days of `patient`'s food log and writes it to a temporary .csv file.
    static func foodFile(for patient: ProfileRow) async throws -> URL {
        let (from, end) = period
        let logs = try await Backend.shared.foodLogs(userId: patient.id, from: from, to: end)
        return try write(CSV.document(header: header, rows: logs.map(row)), patient: patient, marker: foodMarker)
    }

    /// The same days of blood pressure, blood sugar, symptoms and drinks: one row per entry, oldest first.
    static func readingsFile(for patient: ProfileRow) async throws -> URL {
        let (from, end) = period
        async let vitals = Backend.shared.vitals(userId: patient.id, from: from, to: end)
        async let symptoms = Backend.shared.symptoms(userId: patient.id, from: from, to: end)
        async let fluids = Backend.shared.fluids(userId: patient.id, from: from, to: end)
        var entries: [(time: Date, cells: [String])] = []
        for v in try await vitals {
            if let systolic = v.systolic, let diastolic = v.diastolic {
                entries.append((v.measuredAt, ["Blood pressure", "\(systolic)/\(diastolic)", "mmHg",
                                               v.pulse.map { "Pulse \($0)" } ?? "", CSV.text(v.note ?? "")]))
            } else if let glucose = v.glucoseMgDl {
                entries.append((v.measuredAt, ["Blood sugar", number(glucose, 0), "mg/dL (\(number(glucose / 18, 1)) mmol/L)",
                                               v.glucoseContext?.title ?? "", CSV.text(v.note ?? "")]))
            }
        }
        for s in try await symptoms {
            let detail = s.symptoms.map(\.title) + (s.bristol.map { ["Stool \(BristolScale.title($0).lowercased())"] } ?? [])
            entries.append((s.loggedAt, ["Symptoms", "\(s.severity)", "of 10", detail.joined(separator: "; "), CSV.text(s.note ?? "")]))
        }
        for f in try await fluids {
            entries.append((f.loggedAt, ["Drink", number(f.ml, 0), "ml", "", ""]))
        }
        guard !entries.isEmpty else {
            throw BackendError.message("There are no readings, symptoms or drinks in the last \(days) days.")
        }
        let rows: [[String]] = entries.sorted { $0.time < $1.time }.map { entry in
            [DayKey.key(for: entry.time), timeFormat.string(from: entry.time)] + entry.cells
        }
        let titles = ["date", "time (\(TimeZone.current.identifier))", "type", "value", "unit", "detail", "note"]
        return try write(CSV.document(header: titles, rows: rows), patient: patient, marker: readingsMarker)
    }

    /// The visit summary as a one-page PDF.
    static func summaryFile(_ report: VisitReport, patient: ProfileRow) throws -> URL {
        try write(report.pdf(), patient: patient, marker: summaryMarker, type: "pdf")
    }

    /// The last `days` days, today included.
    private static var period: (from: Date, end: Date) {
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

    /// Deletes exported files, so copies of health data don't stay on the phone.
    static func removeFiles() {
        let folder = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let markers = [foodMarker, readingsMarker, summaryMarker]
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
