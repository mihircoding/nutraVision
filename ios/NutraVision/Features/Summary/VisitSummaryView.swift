import NutraCore
import SwiftUI

/// The last 30 days on one page, to read on the phone or share as a PDF. For the patient, and for a doctor's patient.
struct VisitSummaryView: View {
    let patient: ProfileRow

    @AppStorage(GlucoseUnit.storageKey) private var glucoseUnit = GlucoseUnit.localDefault
    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.localDefault
    @State private var report: VisitReport?
    @State private var error: String?
    @State private var exported: ExportFile?

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            if let report {
                Section {
                    Text(report.name).font(.headline)
                    ForEach(report.details, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
                }
                ForEach(report.sections) { section in
                    Section(section.title) { ForEach(section.lines, id: \.self) { Text($0) } }
                }
                Section { Text(VisitReport.note).font(.footnote).foregroundStyle(.secondary) }
            } else if error == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Visit summary")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Task { await share() } } label: { Label("Share as PDF", systemImage: "square.and.arrow.up") }
                    .disabled(report == nil)
            }
        }
        .sheet(item: $exported, onDismiss: { DiaryExport.removeFiles() }) { ShareSheet(url: $0.url) }
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            report = try await VisitReport.load(for: patient, glucoseUnit: glucoseUnit, weightUnit: weightUnit)
            error = nil
        } catch {
            if Task.isCancelled { return }
            report = nil  // a page that couldn't be brought up to date must not be shared as today's
            self.error = error.localizedDescription
        }
    }

    private func share() async {
        guard let report else { return }
        do {
            try await Backend.shared.recordAccess(to: [patient.id], .exported)
            exported = ExportFile(url: try DiaryExport.summaryFile(report, patient: patient))
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// What the page says.
struct VisitReport {
    static let days = 30
    static let note = "Entered by the patient or a connected device, and not checked by NutraVision. Entries that haven't synced from the patient's iPhone are missing. Not medical advice."

    let name: String
    let details: [String]
    let sections: [VisitSummary.Section]

    @MainActor
    static func load(for patient: ProfileRow, glucoseUnit: GlucoseUnit, weightUnit: WeightUnit) async throws -> VisitReport {
        // Today's targets, and proof of access: once sharing ends the server returns no rows, which would read as "nothing logged".
        guard let profile = try await Backend.shared.profiles(ids: [patient.id]).first else {
            throw BackendError.message("\(patient.displayName) no longer shares their records with you.")
        }
        try await Backend.shared.recordAccess(to: [patient.id], .summary)
        let today = Backend.dayInterval(Date())
        let from = Calendar.current.date(byAdding: .day, value: 1 - days, to: today.start) ?? today.start
        async let vitalRows = Backend.shared.vitals(userId: patient.id, from: from, to: today.end)
        async let weightRows = Backend.shared.weights(userId: patient.id, from: from, to: today.end)
        async let symptomRows = Backend.shared.symptoms(userId: patient.id, from: from, to: today.end)
        async let fluidRows = Backend.shared.fluids(userId: patient.id, from: from, to: today.start)
        async let workoutRows = profile.addExerciseKcal ? Backend.shared.workouts(userId: patient.id, from: from, to: today.start) : []
        async let foodRows = Backend.shared.foodLogs(userId: patient.id, from: from, to: today.start)

        var input = VisitSummary.Input(days: days, targets: profile.targets)
        let vitals = try await vitalRows
        input.bloodPressure = vitals.compactMap { v in
            v.systolic.flatMap { s in v.diastolic.map { (systolic: s, diastolic: $0) } }
        }
        input.glucose = vitals.compactMap { v in v.glucoseMgDl.map { (mgDl: $0, context: v.glucoseContext ?? .other) } }
        input.weights = try await weightRows.map(\.weighIn)
        input.conditions = profile.conditions
        input.symptoms = try await symptomRows.map(\.entry)
        let drinks = Dictionary(grouping: try await fluidRows, by: { DayKey.key(for: $0.loggedAt) })
        input.fluidDays = drinks.values.map { day in day.reduce(0) { $0 + $1.ml } }
        let foods = Dictionary(grouping: try await foodRows, by: { DayKey.key(for: $0.loggedAt) })
        input.foodDays = foods.values.map { day in day.map(\.total).sum() }
        let burned = Dictionary(grouping: try await workoutRows, by: { DayKey.key(for: $0.startedAt) })
            .mapValues { $0.reduce(0) { $0 + $1.kcal } }
        let goals = profile.dayGoals
        if goals.varies || !burned.isEmpty, !foods.isEmpty {
            input.foodGoals = foods.map { key, rows in
                profile.goalKcal(on: rows[0].loggedAt, exerciseKcal: burned[key] ?? 0, goals: goals)
            }
        }
        input.fluidLimitMl = profile.fluidLimitMl
        input.mineralLimits = profile.mineralLimits

        var details: [String] = []
        if let born = profile.birthDateText { details.append("Born \(born)") }
        let conditions = profile.conditions.filter { $0 != "general" }.map { ConditionCatalog.condition(id: $0).name }
        if !conditions.isEmpty { details.append("Conditions: \(conditions.joined(separator: ", "))") }
        let dates = Date.FormatStyle(date: .abbreviated, time: .omitted)
        details.append("\(from.formatted(dates)) to \(Date().formatted(dates)). Food and drinks leave out today.")
        return VisitReport(name: profile.displayName, details: details,
                           sections: VisitSummary.sections(input, formatGlucose: { glucoseUnit.format($0) },
                                                           formatWeight: { weightUnit.format(kg: $0) }))
    }

    /// Black on white whatever the phone's appearance, continuing on another page when it's long.
    @MainActor
    func pdf() -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 792)  // fits both A4 and US Letter
        let margin: CGFloat = 48
        let width = page.width - 2 * margin
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            var y = margin
            func draw(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = .black,
                      before: CGFloat = 0, keepWithNext: CGFloat = 0) {
                let string = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                                           .foregroundColor: color])
                let box = string.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                              options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                let height = ceil(box.height)
                if y > margin { y += before }
                if y + height + keepWithNext > page.height - margin {
                    context.beginPage()
                    y = margin
                }
                string.draw(with: CGRect(x: margin, y: y, width: width, height: height),
                            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += height + 2
            }
            draw("Visit summary", size: 12, color: .darkGray)
            draw(name, size: 20, weight: .bold)
            for line in details { draw(line, size: 10, color: .darkGray) }
            for section in sections {
                draw(section.title, size: 13, weight: .semibold, before: 12, keepWithNext: 20)
                for line in section.lines { draw(line, size: 11) }
            }
            draw(VisitReport.note, size: 9, color: .darkGray, before: 16)
        }
    }
}
