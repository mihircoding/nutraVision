import NutraCore
import SwiftUI

/// The numbers and date of an entry that the server refused, to put right and send again.
struct FixEntryView: View {
    let change: PendingChange

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var entry: Entry?
    @State private var name = ""
    @State private var date = Date()
    @State private var first = ""
    @State private var second = ""
    @State private var error: String?
    @State private var saving = false
    private let unit = WeightUnit.current
    private let glucoseUnit = GlucoseUnit.current

    private enum Entry {
        case food(FoodLogRow), fluid(FluidLogRow), weight(WeightLogRow), workout(WorkoutRow), vital(VitalLogRow), symptom(SymptomLogRow)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let entry {
                    Section {
                        if case .food = entry { TextField("Name", text: $name) }
                        DatePicker("Date", selection: $date)
                        ForEach(labels(entry), id: \.self) { label in
                            number(label, label == labels(entry).first ? $first : $second)
                        }
                    } footer: {
                        Text(change.failure ?? "")
                    }
                } else {
                    Text("This entry can't be changed. Discard it and log it again.").foregroundStyle(.secondary)
                }
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            }
            .navigationTitle("Fix entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving || fixed == nil) }
            }
            .onAppear { if entry == nil { load() } }
        }
        .presentationDetents([.medium, .large])
    }

    private func number(_ label: String, _ text: Binding<String>) -> some View {
        LabeledContent(label) {
            TextField("0", text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityLabel(label)
        }
    }

    private func labels(_ entry: Entry) -> [String] {
        switch entry {
        case .food: return ["Servings", "Calories per serving"]
        case .fluid: return ["Amount (ml)"]
        case .weight: return ["Weight (\(unit.rawValue))"]
        case .workout: return ["Minutes", "Calories"]
        case .vital(let vital):
            return vital.kind == .bloodPressure ? ["Systolic (top)", "Diastolic (bottom)"] : ["Blood sugar (\(glucoseUnit.rawValue))"]
        case .symptom: return ["How bad, 1 to 10"]
        }
    }

    private func text(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    private func load() {
        guard let data = change.payload else { return }
        let decoder = JSONDecoder()
        switch change.table {
        case .food:
            guard let food = try? decoder.decode(FoodLogRow.self, from: data) else { return }
            name = food.name
            date = food.loggedAt
            first = text(food.servings)
            second = text(food.perServing.kcal)
            entry = .food(food)
        case .fluids:
            guard let fluid = try? decoder.decode(FluidLogRow.self, from: data) else { return }
            date = fluid.loggedAt
            first = text(fluid.ml)
            entry = .fluid(fluid)
        case .weights:
            guard let weight = try? decoder.decode(WeightLogRow.self, from: data) else { return }
            date = weight.measuredAt
            first = text(unit.value(fromKg: weight.weightKg))
            entry = .weight(weight)
        case .workouts:
            guard let workout = try? decoder.decode(WorkoutRow.self, from: data) else { return }
            date = workout.startedAt
            first = text(workout.durationMin)
            second = text(workout.kcal)
            entry = .workout(workout)
        case .vitals:
            guard let vital = try? decoder.decode(VitalLogRow.self, from: data) else { return }
            date = vital.measuredAt
            if let systolic = vital.systolic, let diastolic = vital.diastolic {
                first = "\(systolic)"
                second = "\(diastolic)"
            } else if let mgDl = vital.glucoseMgDl {
                first = text(glucoseUnit.value(mgDl))
            }
            entry = .vital(vital)
        case .symptoms:
            guard let symptom = try? decoder.decode(SymptomLogRow.self, from: data) else { return }
            date = symptom.loggedAt
            first = "\(symptom.severity)"
            entry = .symptom(symptom)
        }
    }

    /// The entry as typed; nil while a number isn't possible.
    private var fixed: Entry? {
        switch entry {
        case .food(var food)?:
            let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !typed.isEmpty, let servings = NumberInput.parse(first, in: 0.001...1_000),
                  let kcal = NumberInput.parse(second, in: NumberInput.kcal) else { return nil }
            food.name = typed
            food.loggedAt = date
            food.servings = servings
            food.perServing.kcal = kcal
            return .food(food)
        case .fluid(var fluid)?:
            guard let ml = NumberInput.parse(first, in: 1...5_000) else { return nil }
            fluid.loggedAt = date
            fluid.ml = ml
            return .fluid(fluid)
        case .weight(var weight)?:
            guard let kg = NumberInput.parse(first, in: 1...2_000).map(unit.kg(from:)),
                  NumberInput.bodyWeightKg.contains(kg) else { return nil }
            weight.measuredAt = date
            weight.weightKg = kg
            return .weight(weight)
        case .workout(var workout)?:
            guard let minutes = NumberInput.parse(first, in: NumberInput.minutes),
                  let kcal = NumberInput.parse(second, in: NumberInput.kcal) else { return nil }
            workout.startedAt = date
            workout.durationMin = minutes
            workout.kcal = kcal
            return .workout(workout)
        case .vital(var vital)?:
            vital.measuredAt = date
            if vital.kind == .bloodPressure {
                guard let systolic = NumberInput.parse(first, in: 50...300), let diastolic = NumberInput.parse(second, in: 30...200),
                      systolic > diastolic else { return nil }
                vital.systolic = Int(systolic.rounded())
                vital.diastolic = Int(diastolic.rounded())
            } else {
                guard let typed = NumberInput.parse(first, in: 0.1...1_000) else { return nil }
                let mgDl = (glucoseUnit.mgDl(fromEntered: typed) * 10).rounded() / 10
                guard (10...1_000).contains(mgDl) else { return nil }
                vital.glucoseMgDl = mgDl
            }
            return .vital(vital)
        case .symptom(var symptom)?:
            guard let severity = NumberInput.parse(first, in: 1...10) else { return nil }
            symptom.loggedAt = date
            symptom.severity = Int(severity.rounded())
            return .symptom(symptom)
        case nil: return nil
        }
    }

    private func save() {
        guard let fixed else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                switch fixed {
                case .food(let food):
                    try await DiarySync.shared.update([food])
                    await HealthSync.shared.remove(food.id)  // Health has no update: replace the entry
                    await HealthSync.shared.save(food)
                case .fluid(let fluid): try await DiarySync.shared.update([fluid])
                case .weight(let weight):
                    try DiarySync.shared.correctProfileWeight(change, to: weight.weightKg)
                    try await DiarySync.shared.update([weight])
                    app.weightsVersion += 1
                case .workout(let workout): try await DiarySync.shared.update([workout])
                case .vital(let vital):
                    try await DiarySync.shared.update([vital])
                    await HealthReadings.shared.remove(vital.id)
                    await HealthReadings.shared.save(vital)
                    app.vitalsVersion += 1
                case .symptom(let symptom):
                    try await DiarySync.shared.update([symptom])
                    app.symptomsVersion += 1
                }
                try? await app.reloadToday()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
