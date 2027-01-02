import NutraCore
import SwiftUI

/// Change the amount and meal of one logged food.
struct EditLogSheet: View {
    let row: FoodLogRow
    let onSaved: () async -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var servings: Double
    @State private var amountValid = true
    @State private var meal: Meal
    @State private var error: String?
    @State private var saving = false

    init(row: FoodLogRow, onSaved: @escaping () async -> Void) {
        self.row = row
        self.onSaved = onSaved
        _servings = State(initialValue: row.servings)
        _meal = State(initialValue: row.meal)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(row.name) {
                    AmountFields(servings: $servings, isValid: $amountValid, servingDesc: row.servingDesc, servingGrams: row.servingGrams)
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Text("\(Int(row.perServing.scaled(by: servings).kcal.rounded())) kcal").foregroundStyle(.secondary)
                }
                if let error {
                    Section {
                        Text(error).font(.footnote).foregroundStyle(Theme.bad)
                        Button("Retry") { save() }.buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Edit entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving || !amountValid) }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        var updated = row
        updated.servings = servings
        updated.meal = meal
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await Backend.shared.updateFoodLog(updated)
                await HealthSync.shared.remove(updated.id)  // Health has no update: replace the entry
                await HealthSync.shared.save(updated)
                await onSaved()
                if row.userId == Backend.shared.userId { await app.refresh() }
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
