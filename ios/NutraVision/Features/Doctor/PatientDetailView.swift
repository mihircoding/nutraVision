import NutraCore
import SwiftUI

/// A linked patient, read-only: Diary | Progress | Body (vitals, fluids, weigh-ins, workouts) | Plan & history,
/// plus the doctor's own private Notes.
struct PatientDetailView: View {
    /// The patient as the list knew them; `fresh` replaces it once the server confirms access.
    private let listed: ProfileRow
    @State private var fresh: ProfileRow?
    private var patient: ProfileRow { fresh ?? listed }

    /// The server answers a doctor who lost access with empty lists, not an error, and those would read as "nothing
    /// logged". So nothing about the patient shows until it says this doctor may still see them.
    private enum Access: Equatable { case checking, allowed, ended, failed(String) }
    @State private var access = Access.checking
    @Environment(\.scenePhase) private var scenePhase

    private enum Segment: String, CaseIterable {
        case diary = "Diary", progress = "Progress", bodyLog = "Body", plan = "Plan", notes = "Notes"
    }

    @State private var segment = Segment.diary
    @State private var sending = false
    /// The last 30 days as a CSV file, made only when the doctor asks and removed when they leave the patient.
    @State private var exported: ExportFile?
    @State private var showSummary = false
    @State private var exporting = false
    @State private var exportTask: Task<Void, Never>?
    @State private var exportError: String?
    @State private var sentCount = 0
    private let drafts: PatientsModel
    private var noteDraft: Binding<String> {
        let id = listed.id
        return Binding(get: { drafts.noteDrafts[id] ?? "" }, set: { drafts.noteDrafts[id] = $0.isEmpty ? nil : $0 })
    }

    init(patient: ProfileRow, drafts: PatientsModel) {
        listed = patient
        self.drafts = drafts
    }

    var body: some View {
        Group {
            switch access {
            case .checking:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .allowed:
                sections
            case .ended:
                ContentUnavailableView("No longer shared with you", systemImage: "person.crop.circle.badge.xmark",
                                       description: Text("\(patient.displayName) stopped sharing, or your account is waiting for verification. To see their data again, send a new request."))
            case .failed(let message):
                List { InlineError(message: message) { Task { await checkAccess() } } }
            }
        }
        .task { await checkAccess() }
        .onChange(of: segment) { Task { await checkAccess() } }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await checkAccess() } } }
        .navigationTitle(patient.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Always say whose chart this is: name and birth date, on every section.
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text(patient.displayName).font(.headline).lineLimit(1)
                    if let born = patient.birthDateText {
                        Text("Born \(born)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task {
                        await checkAccess()  // start from today's targets, or sending would undo newer ones
                        if access == .allowed { sending = true }
                    }
                } label: { Label("Send recommendation", systemImage: "paperplane") }
                    .disabled(access != .allowed)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button { showSummary = true } label: { Label("Visit summary", systemImage: "doc.text") }
                    .disabled(access != .allowed)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    exportTask = Task { await export { try await DiaryExport.foodFile(for: $0) } }
                } label: {
                    Label("Export \(DiaryExport.days) days of food (CSV)", systemImage: "square.and.arrow.up")
                }
                .disabled(exporting || access != .allowed)
            }
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    exportTask = Task { await export { try await DiaryExport.readingsFile(for: $0) } }
                } label: {
                    Label("Export \(DiaryExport.days) days of readings (CSV)", systemImage: "square.and.arrow.up")
                }
                .disabled(exporting || access != .allowed)
            }
        }
        .sheet(isPresented: $sending, onDismiss: { sentCount += 1 }) { SendRecommendationView(patient: patient) }
        .sheet(isPresented: $showSummary) {
            NavigationStack {
                VisitSummaryView(patient: patient)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showSummary = false } } }
            }
        }
        .sheet(item: $exported) { ShareSheet(url: $0.url) }
        .alert("Couldn't export", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
            Button("OK") { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
        .onDisappear {
            exportTask?.cancel()  // or it would leave its file behind after this
            DiaryExport.removeFiles()
        }
    }

    private var sections: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $segment) {
                ForEach(Segment.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)
            switch segment {
            case .diary:
                DiaryView(userId: patient.id, readOnly: true, subject: patient)
            case .progress:
                NutritionProgressView(userId: patient.id, subject: patient)
            case .bodyLog:
                PatientBodyList(patient: patient)
            case .plan:
                PatientPlanHistory(patient: patient).id(sentCount)  // reload after sending
            case .notes:
                ClinicalNotesView(patient: patient, draft: noteDraft)
            }
        }
    }

    private func checkAccess() async {
        do {
            try await Backend.shared.recordAccess(to: [listed.id], .opened)
            if let row = try await Backend.shared.profiles(ids: [listed.id]).first {
                fresh = row
                access = .allowed
            } else {
                access = .ended
            }
        } catch {
            if Task.isCancelled || access == .allowed { return }  // offline: each section shows its own error
            access = .failed(error.localizedDescription)
        }
    }

    private func export(_ file: (ProfileRow) async throws -> URL) async {
        exporting = true
        do {
            await checkAccess()
            guard access == .allowed else {
                exporting = false
                return
            }
            try await Backend.shared.recordAccess(to: [patient.id], .exported)
            exported = ExportFile(url: try await file(patient))
        } catch {
            if !Task.isCancelled { exportError = error.localizedDescription }
        }
        exporting = false
    }
}

/// Last 90 days of blood pressure, blood sugar, weigh-ins and workouts, 30 days of symptoms and
/// 14 days of fluids; newest first.
private struct PatientBodyList: View {
    let patient: ProfileRow
    private var userId: UUID { patient.id }
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(GlucoseUnit.storageKey) private var unit = GlucoseUnit.localDefault
    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.localDefault
    @State private var weights: [WeightLogRow] = []
    @State private var workouts: [WorkoutRow] = []
    /// Oldest first.
    @State private var vitals: [VitalLogRow] = []
    @State private var fluidDays: [FluidDay] = []
    /// Oldest first.
    @State private var symptoms: [SymptomLogRow] = []
    @State private var triggers = SymptomTriggers.Result.empty
    @State private var error: String?
    @State private var loaded = false

    private struct FluidDay: Identifiable {
        let day: Date
        let ml: Double
        var id: Date { day }
    }

    private var bloodPressure: [VitalLogRow] { vitals.filter { $0.kind == .bloodPressure } }
    private var glucose: [VitalLogRow] { vitals.filter { $0.kind == .glucose } }

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            if loaded { Section { MayNotHaveSyncedNote() } }
            Section { NavigationLink("Body measurements") { MeasurementsView(userId: patient.id, subject: patient) } }
            Section("Blood pressure") {
                if bloodPressure.isEmpty { EmptyNote("No readings in the last 90 days", loaded: loaded, failed: error != nil) }
                BloodPressureSummary(readings: bloodPressure)
                if bloodPressure.count >= 2 { BloodPressureChart(readings: bloodPressure) }
                ForEach(bloodPressure.reversed().prefix(20)) { VitalRowView(vital: $0, unit: unit, pregnant: patient.isPregnant) }
                newestNote(of: bloodPressure.count)
            }
            Section("Blood sugar") {
                if glucose.isEmpty { EmptyNote("No readings in the last 90 days", loaded: loaded, failed: error != nil) }
                GlucoseSummary(readings: glucose, unit: unit)
                if glucose.count >= 2 { GlucoseChart(readings: glucose, unit: unit, pregnant: patient.isPregnant) }
                ForEach(glucose.reversed().prefix(20)) { VitalRowView(vital: $0, unit: unit, pregnant: patient.isPregnant) }
                newestNote(of: glucose.count)
                if glucose.contains(where: { $0.source == .healthkit }) {
                    Text(HealthReadingsSection.sensorNote).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                if symptoms.isEmpty { EmptyNote("No symptoms in the last 30 days", loaded: loaded, failed: error != nil) }
                if !symptoms.isEmpty { SymptomChart(rows: symptoms) }
                if !triggers.candidates.isEmpty {
                    Text("Often followed by symptoms").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    TriggerRows(result: triggers)
                }
                ForEach(symptoms.reversed().prefix(20)) { SymptomRowView(row: $0) }
                newestNote(of: symptoms.count)
            } header: {
                Text("Symptoms, last 30 days")
            } footer: {
                if !triggers.candidates.isEmpty {
                    Text("Foods logged in the 6 hours before symptoms, compared with the patient's other meals. A pattern to discuss, not a diagnosis.")
                }
            }
            Section {
                if fluidDays.isEmpty { EmptyNote("No drinks in the last 14 days", loaded: loaded, failed: error != nil) }
                ForEach(fluidDays) { entry in
                    let over = patient.fluidLimitMl.map { entry.ml > $0 } ?? false
                    HStack {
                        Text(entry.day, format: .dateTime.weekday(.abbreviated).month().day())
                        Spacer()
                        Text("\(Int(entry.ml.rounded())) ml").monospacedDigit()
                            .foregroundStyle(over ? Theme.bad : .secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Fluids, last 14 days")
            } footer: {
                if let limit = patient.fluidLimitMl { Text("Patient's limit: \(Int(limit)) ml a day.") }
            }
            Section("Weight") {
                if weights.isEmpty { EmptyNote("No weigh-ins in the last 90 days", loaded: loaded, failed: error != nil) }
                ForEach(weights.reversed()) { w in
                    HStack {
                        Text(w.measuredAt, format: .dateTime.month().day().year())
                        if w.source == .healthkit { HealthHeart() }
                        Spacer()
                        Text(weightUnit.format(kg: w.weightKg)).foregroundStyle(.secondary)
                    }
                }
            }
            Section("Workouts") {
                if workouts.isEmpty { EmptyNote("No workouts in the last 90 days", loaded: loaded, failed: error != nil) }
                ForEach(workouts.reversed()) { w in
                    HStack {
                        VStack(alignment: .leading) {
                            HStack(spacing: 4) {
                                Text(w.kind.title)
                                if w.source == .healthkit { HealthHeart() }
                            }
                            Text(w.startedAt, format: .dateTime.month().day().year())
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(Int(w.durationMin.rounded())) min · \(Int(w.kcal.rounded())) kcal")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        // New readings while the phone was away: a list from yesterday must not pass for today's.
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await load() } } }
    }

    /// Says that a list is cut short; the chart above it has every reading.
    @ViewBuilder private func newestNote(of count: Int) -> some View {
        if count > 20 { Text("Newest 20 of \(count)").font(.footnote).foregroundStyle(.secondary) }
    }

    private func load() async {
        let end = Backend.dayInterval(Date()).end
        let from = Calendar.current.date(byAdding: .day, value: -90, to: end) ?? end
        let fluidsFrom = Calendar.current.date(byAdding: .day, value: -14, to: end) ?? end
        let symptomsFrom = Calendar.current.date(byAdding: .day, value: -30, to: end) ?? end
        do {
            // All at once, so a doctor doesn't wait for five requests in a row.
            async let weightRows = Backend.shared.weights(userId: userId, from: from, to: end)
            async let workoutRows = Backend.shared.workouts(userId: userId, from: from, to: end)
            async let vitalRows = Backend.shared.vitals(userId: userId, from: from, to: end)
            async let drinkRows = Backend.shared.fluids(userId: userId, from: fluidsFrom, to: end)
            async let symptomRows = Backend.shared.symptoms(userId: userId, from: symptomsFrom, to: end)
            let rows = try await (weightRows, workoutRows, vitalRows, drinkRows, symptomRows)
            try await Backend.shared.requireAccess(to: userId)
            weights = rows.0
            workouts = rows.1
            vitals = rows.2
            let byDay = Dictionary(grouping: rows.3) { Calendar.current.startOfDay(for: $0.loggedAt) }
            fluidDays = byDay.map { day, drinks in FluidDay(day: day, ml: drinks.reduce(0) { $0 + $1.ml }) }
                .sorted { $0.day > $1.day }
            symptoms = rows.4
            loaded = true
            error = nil
            if symptoms.isEmpty { triggers = .empty }
            if !symptoms.isEmpty,
               let logs = try? await Backend.shared.foodLogs(userId: userId, from: symptomsFrom, to: end) {
                triggers = SymptomTriggers.analyze(meals: logs.map { (name: $0.name, time: $0.loggedAt) },
                                                   symptoms: symptoms.map(\.entry), asOf: Date())
            }
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}

/// The patient's active plan and what this doctor has recommended, with each status.
private struct PatientPlanHistory: View {
    let patient: ProfileRow
    private var userId: UUID { patient.id }
    @Environment(\.scenePhase) private var scenePhase

    @State private var plan: DietPlanRow?
    /// As of the last load: another doctor's targets may have been accepted since the chart was opened.
    @State private var current: ProfileRow?
    @State private var sent: [RecommendationRow] = []
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            Section {
                Text(numbers((current ?? patient).targets))
                if let higher = (current ?? patient).higherDaysText {
                    Text("\(higher), with the same average over the week").font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Current targets")
            } footer: {
                Text("The diary and warnings use these.")
            }
            Section("Active plan") {
                if let plan {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(plan.name).font(.headline)
                        if let notes = plan.notes, !notes.isEmpty {
                            Text(notes).font(.footnote).foregroundStyle(.secondary)
                        }
                        Text("Written in the plan: \(numbers(plan.targets))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    EmptyNote("No active plan", loaded: loaded, failed: error != nil)
                }
            }
            Section("Recommendations sent") {
                if sent.isEmpty { EmptyNote("None yet", loaded: loaded, failed: error != nil) }
                ForEach(sent) { rec in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(title(rec.kind))
                            Spacer()
                            Text(rec.status.rawValue.capitalized).font(.footnote.bold()).foregroundStyle(color(rec.status))
                        }
                        if let message = rec.message, !message.isEmpty {
                            Text(message).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await load() } } }
    }

    private func numbers(_ t: Targets) -> String {
        "\(Int(t.kcal.rounded())) kcal · sodium \(Int(t.sodiumMg.rounded())) mg"
    }

    private func title(_ kind: RecommendationKind) -> String {
        switch kind {
        case .targets: return "New targets"
        case .dietPlan: return "Diet plan"
        case .note: return "Note"
        }
    }

    private func color(_ status: RecommendationStatus) -> Color {
        switch status {
        case .pending: return Theme.moderation
        case .accepted: return Theme.good
        case .declined: return Theme.bad
        }
    }

    private func load() async {
        do {
            let plans = try await Backend.shared.dietPlans(userId: userId)
            let all = try await Backend.shared.recommendations()
            current = try await Backend.shared.requireAccess(to: userId)
            plan = plans.first { $0.isActive }
            sent = all.filter { $0.patientId == userId }
            loaded = true
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}
