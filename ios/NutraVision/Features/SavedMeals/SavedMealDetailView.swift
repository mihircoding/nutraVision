import NutraCore
import SwiftUI

/// A saved meal or own recipe: what is in it, how it fits, and adding it to the diary.
struct SavedMealDetailView: View {
    let saved: SavedMealRow
    let date: Date
    var onLogged: (() -> Void)?

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @Environment(\.dismiss) private var dismiss
    @State private var portion = 1.0
    @State private var meal: Meal
    @State private var editing = false
    @State private var planning = false
    @State private var confirmingDelete = false
    @State private var saving = false
    @State private var error: String?

    init(saved: SavedMealRow, meal: Meal, date: Date, onLogged: (() -> Void)? = nil) {
        self.saved = saved
        self.date = date
        self.onLogged = onLogged
        _meal = State(initialValue: meal)
    }

    /// As it is now: it can be edited from here.
    private var row: SavedMealRow { FoodLibrary.shared.meals?.first { $0.id == saved.id } ?? saved }

    var body: some View {
        let row = self.row
        return List {
            Section {
                Text(row.name).font(.headline)
                if row.kind == .recipe {
                    Text(row.subtitle).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section(row.kind == .recipe ? "Ingredients" : "Foods") {
                ForEach(row.items) { SavedFoodLabel(food: $0) }
            }
            UncountedLines(row: row)
            if let source = row.source {
                Section {
                    Link(destination: source) { Label("Open the recipe", systemImage: "safari") }
                } footer: {
                    Text("How to make it is on " + RecipeLink.site(of: source) + ".")
                }
            }
            addSection(row)
            Section("Nutrition for this portion") {
                NutritionLabel(nutrients: row.perServing.scaled(by: portion))
                MineralGaps(foods: row.items.map(\.perServing))
            }
            Section("Fit for you") { VerdictBadge(verdict: verdict(row), missing: app.missing(row.missing, in: row.items.map(\.perServing))) }
        }
        .navigationTitle(row.kind == .recipe ? "My recipe" : "Saved meal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Add to plan", systemImage: "calendar.badge.plus") { planning = true }
                    Button("Edit", systemImage: "pencil") { editing = true }
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Options")
            }
        }
        .sheet(isPresented: $planning) { AddToPlanSheet(dish: PlannableDish(row)) }
        .sheet(isPresented: $editing) { SavedMealEditor(meal: row, isNew: false) }
        .confirmationDialog("Delete \(row.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete(row) }
        } message: {
            Text("What you already logged stays in your diary.")
        }
    }

    private func addSection(_ row: SavedMealRow) -> some View {
        Section("Add to diary") {
            Stepper(value: $portion, in: 0.25...20, step: 0.25) {
                let amount = portion.formatted(.number.precision(.fractionLength(0...2)))
                Text(row.kind == .recipe ? "Servings: \(amount)" : "Portion: \(amount)")
            }
            Picker("Meal", selection: $meal) {
                ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            Button { add(row) } label: {
                Text(error == nil ? "Add to diary" : "Retry").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent)
            .disabled(saving)
        }
    }

    /// Counts the potassium that is listed, even when some foods leave it out: too much of it is worth a warning anyway.
    private func verdict(_ row: SavedMealRow) -> Verdict {
        let total = row.items.map(\.total).sum().scaled(by: portion / max(row.servings, 0.01))
        return app.verdict(name: row.verdictName, item: total, day: logDay)
    }

    private func add(_ row: SavedMealRow) {
        saving = true
        error = nil
        let rows = row.logRows(portion: portion, date: date, meal: meal)
        Task {
            defer { saving = false }
            do {
                try await app.addLogs(rows)
                if let onLogged { onLogged() } else { dismiss() }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func delete(_ row: SavedMealRow) {
        Task {
            do {
                try await FoodLibrary.shared.delete(row)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

/// What a recipe's nutrition leaves out, so that it never passes for none.
private struct UncountedLines: View {
    let row: SavedMealRow

    var body: some View {
        if let lines = row.notCounted, !lines.isEmpty {
            Section {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Text(line).foregroundStyle(.secondary) }
            } header: {
                Text("Not counted")
            } footer: {
                Text("The nutrition below leaves these out, so sodium and the rest can be higher"
                     + (row.hidesMinerals ? ", and potassium and phosphorus aren't known" : "") + ". Edit the recipe to add them.")
            }
        }
    }
}

struct SavedFoodLabel: View {
    let food: SavedFood

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name)
                Text(food.amount).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(food.total.kcal.rounded())) kcal").foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

extension SavedFood {
    /// "1 cup × 1.5", or "1 cup" for one.
    var amount: String {
        servings == 1 ? servingDesc : "\(servingDesc) × \(servings.formatted(.number.precision(.fractionLength(0...2))))"
    }
}

/// Says why potassium or phosphorus isn't in a total, instead of letting it pass for none.
struct MineralGaps: View {
    let foods: [Nutrients]

    var body: some View {
        ForEach(Mineral.allCases, id: \.self) { mineral in
            if let note = MineralIntake(mineral, in: foods).note {
                Text("\(mineral.title) unknown: \(note).").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
