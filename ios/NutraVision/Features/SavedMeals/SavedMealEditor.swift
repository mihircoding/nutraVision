import NutraCore
import SwiftUI

/// Builds or changes a saved meal or an own recipe. Present as a sheet.
struct SavedMealEditor: View {
    let isNew: Bool
    var onSaved: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var draft: SavedMealRow
    /// As opened, to tell whether there is anything to lose.
    private let original: SavedMealRow
    @State private var picking = false
    @State private var saving = false
    @State private var error: String?
    @State private var confirmingDiscard = false

    init(meal: SavedMealRow, isNew: Bool, onSaved: (() -> Void)? = nil) {
        original = meal
        self.isNew = isNew
        self.onSaved = onSaved
        _draft = State(initialValue: meal)
    }

    private var isRecipe: Bool { draft.kind == .recipe }
    private var name: String { draft.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool {
        !saving && !name.isEmpty && !draft.items.isEmpty && draft.items.count <= SavedMealRow.maxItems
    }
    private var title: String {
        switch (isNew, isRecipe) {
        case (true, true): return "New recipe"
        case (true, false): return "New meal"
        case (false, true): return "Edit recipe"
        case (false, false): return "Edit meal"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name).accessibilityIdentifier("saved-meal-name")
                    if isRecipe {
                        Stepper(value: $draft.servings, in: 1...100, step: 1) {
                            Text("Makes \(Int(draft.servings)) \(draft.servings == 1 ? "serving" : "servings")")
                        }
                    }
                }
                foods
                if let lines = draft.notCounted, !lines.isEmpty {
                    Section {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Text(line) }
                            .onDelete { draft.notCounted?.remove(atOffsets: $0) }
                    } header: {
                        Text("Not counted")
                    } footer: {
                        Text("These are in the recipe but not in its nutrition. Add one above to count it, then swipe left here to remove it.")
                    }
                }
                if !draft.items.isEmpty {
                    Section(isRecipe ? "Nutrition per serving" : "Nutrition") {
                        NutritionLabel(nutrients: draft.perServing)
                        MineralGaps(foods: draft.items.map(\.perServing))
                        if let note = MissingNutrients.note(draft.missing) {
                            Label(note, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.moderation)
                        }
                    }
                }
                if let error { Section { InlineError(message: error) { save() } } }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if draft == original { dismiss() } else { confirmingDiscard = true } }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(!canSave) }
            }
            .confirmationDialog("Discard your changes?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(draft != original || saving)
        .sheet(isPresented: $picking) {
            AddFoodView(meal: MealSlot.meal(at: Date()), date: Date(), onPickFood: { draft.items.append($0) })
        }
    }

    private var foods: some View {
        Section {
            ForEach($draft.items) { $food in
                NavigationLink { SavedFoodAmountView(food: $food) } label: { SavedFoodLabel(food: food) }
            }
            .onDelete { draft.items.remove(atOffsets: $0) }
            Button(isRecipe ? "Add ingredient" : "Add food", systemImage: "plus") { picking = true }
                .disabled(draft.items.count >= SavedMealRow.maxItems)
        } header: {
            Text(isRecipe ? "Ingredients" : "Foods")
        } footer: {
            if draft.items.count > SavedMealRow.maxItems {
                Text("Up to \(SavedMealRow.maxItems) foods fit. Remove some first.").foregroundStyle(Theme.bad)
            } else if !draft.items.isEmpty {
                Text(isNew ? "Tap a food to change its amount, or swipe left to remove it."
                     : "Tap a food to change its amount, or swipe left to remove it. What you already logged stays as it is.")
            }
        }
    }

    private func save() {
        var row = draft
        row.name = String(name.prefix(SavedMealRow.maxName))
        let saved = row
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await FoodLibrary.shared.save(saved, isNew: isNew)
                onSaved?()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct SavedFoodAmountView: View {
    @Binding var food: SavedFood
    @State private var isValid = true

    var body: some View {
        Form {
            Section {
                AmountFields(servings: $food.servings, isValid: $isValid, servingDesc: food.servingDesc, servingGrams: food.servingGrams)
            } header: {
                Text(food.name)
            } footer: {
                if !isValid { Text("That isn't an amount, so it stays at \(food.amount).").foregroundStyle(Theme.bad) }
            }
            Section("Nutrition") { NutritionLabel(nutrients: food.total) }
        }
        .navigationTitle("Amount")
        .navigationBarTitleDisplayMode(.inline)
        .keyboardDoneButton()
    }
}
