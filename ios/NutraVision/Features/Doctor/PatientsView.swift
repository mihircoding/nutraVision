import Combine
import NutraCore
import Observation
import SwiftUI

/// Message in red with a Retry button; the one inline-error pattern of the doctor screens.
struct InlineError: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message).font(.footnote).foregroundStyle(Theme.bad)
            Button("Retry", action: retry).buttonStyle(.bordered)
        }
    }
}

/// One accepted patient with the last week of intake boiled down for the list.
struct PatientSummary: Identifiable {
    let profile: ProfileRow
    /// Nil when nothing is logged today.
    let todayKcal: Double?
    /// Average kcal over the earlier days of the week that have any log; nil when none has. Today isn't over yet,
    /// and counting it would look like undereating every morning.
    let averageKcal: Double?
    let averagedDays: Int
    /// Urgent ones first.
    let flags: [DoctorFlag]
    var urgentCount: Int { flags.filter(\.isUrgent).count }
    var id: UUID { profile.id }
}

/// Some patients' last 7 days, fetched together for the list, by patient.
private struct PatientWeeks: Sendable {
    let logs: [UUID: [FoodLogRow]]
    let vitals: [UUID: [VitalLogRow]]
    let fluids: [UUID: [FluidLogRow]]
    let symptoms: [UUID: [SymptomLogRow]]
    let weights: [UUID: [WeightLogRow]]
    /// Only fetched for patients whose goal exercise raises.
    let workouts: [UUID: [WorkoutRow]]

    /// `weightsFrom` is further back: a new weigh-in is compared with the month before it.
    @MainActor
    static func load(_ patients: [ProfileRow], from: Date, weightsFrom: Date, to: Date) async throws -> PatientWeeks {
        let ids = patients.map(\.id), active = patients.filter(\.addExerciseKcal).map(\.id)
        let backend = Backend.shared
        async let logs: [FoodLogRow] = backend.allRows("food_logs", by: "logged_at", userIds: ids, from: from, to: to)
        // Not best effort: a list without these would silently miss warnings like "Low glucose".
        async let vitals: [VitalLogRow] = backend.allRows("vital_logs", by: "measured_at", userIds: ids, from: from, to: to)
        async let fluids: [FluidLogRow] = backend.allRows("fluid_logs", by: "logged_at", userIds: ids, from: from, to: to)
        async let symptoms: [SymptomLogRow] = backend.allRows("symptom_logs", by: "logged_at", userIds: ids, from: from, to: to)
        async let weights: [WeightLogRow] = backend.allRows("weight_logs", by: "measured_at", userIds: ids, from: weightsFrom, to: to)
        async let workouts: [WorkoutRow] = backend.allRows("workouts", by: "started_at", userIds: active, from: from, to: to)
        return try await PatientWeeks(
            logs: Dictionary(grouping: logs, by: \.userId), vitals: Dictionary(grouping: vitals, by: \.userId),
            fluids: Dictionary(grouping: fluids, by: \.userId), symptoms: Dictionary(grouping: symptoms, by: \.userId),
            weights: Dictionary(grouping: weights, by: \.userId), workouts: Dictionary(grouping: workouts, by: \.userId))
    }
}

@Observable
@MainActor
final class PatientsModel {
    var patients: [PatientSummary] = []
    var error: String?
    var loaded = false
    /// Half-written notes by patient, so looking at someone else first doesn't lose one. Never stored.
    var noteDrafts: [UUID: String] = [:]

    func load() async {
        do {
            let links = try await Backend.shared.careLinks().filter { $0.status == .accepted }
            let profiles = try await Backend.shared.profiles(ids: links.map(\.patientId))
            try await Backend.shared.recordAccess(to: profiles.map(\.id), .list)
            // Local days: from the start of the day 6 days ago to the end of today.
            let today = Backend.dayInterval(Date())
            let from = Calendar.current.date(byAdding: .day, value: -6, to: today.start) ?? today.start
            let todayKey = DayKey.key(for: today.start)
            let end = today.end
            let weightsFrom = today.start.addingTimeInterval(-Double(RapidWeightLoss.lookbackDays) * 86_400)
            let weightUnit = UserDefaults.standard.string(forKey: WeightUnit.storageKey).flatMap(WeightUnit.init(rawValue:))
                ?? .localDefault
            // Twenty patients per request: one each would be hundreds of requests for a busy clinic, every time the app opens.
            let batches = stride(from: 0, to: profiles.count, by: 20).map { Array(profiles[$0..<min($0 + 20, profiles.count)]) }
            let weekByPatient = try await withThrowingTaskGroup(of: ([UUID], PatientWeeks).self) { group in
                for batch in batches {
                    group.addTask { (batch.map(\.id), try await PatientWeeks.load(batch, from: from, weightsFrom: weightsFrom, to: end)) }
                }
                var out: [UUID: PatientWeeks] = [:]
                for try await (ids, weeks) in group { for id in ids { out[id] = weeks } }
                return out
            }
            var result: [PatientSummary] = []
            for profile in profiles.sorted(by: { $0.fullName < $1.fullName }) {
                guard let weeks = weekByPatient[profile.id] else { continue }
                let id = profile.id
                let logs = weeks.logs[id] ?? [], vitals = weeks.vitals[id] ?? [], weights = weeks.weights[id] ?? []
                let byDay = Dictionary(grouping: logs, by: { DayKey.key(for: $0.loggedAt) })
                let loggedDays = byDay.sorted { $0.key < $1.key }
                let totals: [Nutrients] = loggedDays.map { $0.value.map(\.total).sum() }
                let burned = Dictionary(grouping: weeks.workouts[id] ?? [], by: { DayKey.key(for: $0.startedAt) })
                    .mapValues { $0.reduce(0) { $0 + $1.kcal } }
                let dayGoals = profile.dayGoals
                let goals: [Double] = loggedDays.map { key, rows in
                    profile.goalKcal(on: rows[0].loggedAt, exerciseKcal: burned[key] ?? 0, goals: dayGoals)
                }
                let fluidDays = Dictionary(grouping: weeks.fluids[id] ?? [], by: { DayKey.key(for: $0.loggedAt) })
                    .sorted { $0.key < $1.key }.map { $0.value.reduce(0) { $0 + $1.ml } }
                let symptomFlags: [DoctorFlag] = SymptomFlags.flags(entries: (weeks.symptoms[id] ?? []).map(\.entry), days: 7)
                let gain = RapidWeightGain.find(in: weights.map(\.weighIn), conditions: profile.conditions, now: Date())
                let loss = RapidWeightLoss.find(in: weights.map(\.weighIn), now: Date())
                let weightFlags: [DoctorFlag] = [gain?.flag { weightUnit.format(kg: $0) }, loss?.flag { weightUnit.format(kg: $0) }]
                    .compactMap { $0 }
                let flags: [DoctorFlag] = weightFlags + VitalFlags.flags(
                    bloodPressure: vitals.compactMap { v in v.systolic.flatMap { s in v.diastolic.map { (systolic: s, diastolic: $0) } } },
                    glucose: vitals.compactMap { v in v.glucoseMgDl.map { (mgDl: $0, context: v.glucoseContext ?? .other) } },
                    fluidDays: fluidDays, fluidLimitMl: profile.fluidLimitMl, pregnant: profile.isPregnant)
                    + symptomFlags
                    + PatientFlags.flags(days: totals, targets: profile.targets, dailyGoalKcal: profile.targets.kcal,
                                         goals: goals, mineralLimits: profile.mineralLimits)
                let todayKcal: Double? = byDay[todayKey].map { $0.map(\.total).sum().kcal }
                let earlier: [Double] = byDay.filter { $0.key != todayKey }.map { $0.value.map(\.total).sum().kcal }
                let average: Double? = earlier.isEmpty ? nil : earlier.reduce(0, +) / Double(earlier.count)
                result.append(PatientSummary(profile: profile, todayKcal: todayKcal, averageKcal: average,
                                             averagedDays: earlier.count,
                                             flags: flags.filter(\.isUrgent) + flags.filter { !$0.isUrgent }))
            }
            patients = result
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        loaded = true
    }
}

struct PatientsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @State private var model = PatientsModel()
    @State private var query = ""
    @State private var flaggedFirst = false

    /// Filtered by name or email; optionally the patients with urgent flags, then the most flags, first.
    private var shown: [PatientSummary] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let matching = q.isEmpty ? model.patients : model.patients.filter {
            $0.profile.fullName.localizedCaseInsensitiveContains(q) || $0.profile.email.localizedCaseInsensitiveContains(q)
        }
        guard flaggedFirst else { return matching }
        return matching.enumerated()
            .sorted {
                ($0.element.urgentCount, $0.element.flags.count, -$0.offset) > ($1.element.urgentCount, $1.element.flags.count, -$1.offset)
            }
            .map(\.element)
    }

    var body: some View {
        NavigationStack {
            List {
                if let error = model.error {
                    Section { InlineError(message: error) { Task { await model.load() } } }
                }
                if app.profile?.isVerified == false {
                    Section { VerificationNotice() }
                } else if model.loaded && model.error == nil && model.patients.isEmpty {
                    Section { Text("No patients yet. Send a request from the Requests tab.").foregroundStyle(.secondary) }
                }
                if !query.isEmpty && shown.isEmpty && !model.patients.isEmpty {
                    Section { Text("No patients match \u{201C}\(query)\u{201D}.").foregroundStyle(.secondary) }
                }
                ForEach(shown) { patient in
                    NavigationLink { PatientDetailView(patient: patient.profile, drafts: model) } label: { row(patient) }
                }
                if !shown.isEmpty { Section { MayNotHaveSyncedNote() } }
            }
            .overlay { if !model.loaded { ProgressView() } }
            .navigationTitle("Patients")
            .searchable(text: $query, prompt: "Search patients")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Sort", selection: $flaggedFirst) {
                            Text("By name").tag(false)
                            Text("Needs attention first").tag(true)
                        }
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Sort patients")
                }
            }
            .task { await model.load() }
            // New readings and warnings, and a new "today", after the app was in the background or open past midnight.
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.load() } } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                Task { await model.load() }
            }
            .refreshable {
                await model.load()
                if app.profile?.isVerified == false { await app.refresh() }
            }
        }
    }

    private func row(_ patient: PatientSummary) -> some View {
        let avg = patient.averageKcal.map {
            "avg \(Int($0.rounded()).formatted()) kcal over \(patient.averagedDays) earlier day\(patient.averagedDays == 1 ? "" : "s")"
        } ?? "nothing in the 6 days before"
        let today = patient.todayKcal.map { "Today \(Int($0.rounded()).formatted()) kcal" } ?? "Nothing logged today"
        return VStack(alignment: .leading, spacing: 4) {
            Text(patient.profile.displayName).font(.headline)
            Text("\(today) · \(avg)")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(patient.flags, id: \.self) { flag in
                Label(flag.text, systemImage: flag.isUrgent ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(flag.isUrgent ? .footnote.bold() : .footnote)
                    .foregroundStyle(flag.isUrgent ? Theme.bad : Theme.moderation)
                    .accessibilityLabel(flag.isUrgent ? "Urgent: \(flag.text)" : flag.text)
            }
        }
    }
}
