import NutraCore
import SwiftUI

/// Log a weigh-in. The newest entry also becomes the profile weight, which recomputes automatic targets.
struct LogWeightView: View {
    let onSaved: () async -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var text = ""
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault
    /// The current weight the field starts with; switching units converts it until something else is typed.
    @State private var prefill = ""
    @State private var error: String?
    @State private var saving = false
    /// The weigh-in row is stored; a retry after a profile-save failure must not insert it again.
    @State private var inserted = false
    @State private var newest = false

    private var kg: Double? {
        guard let kg = NumberInput.parse(text, in: 1...2_000).map(unit.kg(from:)),
              NumberInput.bodyWeightKg.contains(kg) else { return nil }
        return kg
    }

    private func prefillCurrentWeight() {
        guard text == prefill, let w = app.profile?.weightKg else { return }
        prefill = unit.value(fromKg: w).formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
        text = prefill
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("0", text: $text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .accessibilityLabel("Weight")
                            .frame(width: 90)
                        WeightUnitPicker(unit: $unit).pickerStyle(.segmented).frame(width: 90)
                    }
                }
                if let error {
                    Section {
                        Text(error).font(.footnote).foregroundStyle(Theme.bad)
                        Button("Retry") { save() }.buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Log weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving || kg == nil) }
            }
            .onAppear { prefillCurrentWeight() }
            .onChange(of: unit) { prefillCurrentWeight() }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard let userId = Backend.shared.userId, let kg else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                let cal = Calendar.current
                if !inserted {
                    // Newest = no stored weigh-in on a later day than the one being logged.
                    let latest = try await Backend.shared.latestWeight(userId: userId)
                    let isNewest = latest.map { cal.startOfDay(for: date) >= cal.startOfDay(for: $0.measuredAt) } ?? true
                    let weightRow = WeightLogRow(userId: userId, measuredAt: date, weightKg: kg,
                                                 source: .manual, healthkitUuid: nil)
                    let saved = try await Backend.shared.insertWeight(weightRow)
                    await HealthSync.shared.save(saved)
                    inserted = true
                    app.weightsVersion += 1  // stored, even if the profile update below fails and the user cancels
                    newest = isNewest
                }
                if newest {
                    // The server's copy: a save sends every column, and a stale one could undo targets a doctor just set.
                    var profile = try await Backend.shared.profile(id: userId)
                    profile.weightKg = kg
                    try await app.saveProfile(profile)
                }
                app.weightsVersion += 1
                await onSaved()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
