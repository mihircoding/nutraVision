import NutraCore
import SwiftUI

/// The foods an AI scan found, to check before they go in the diary: amounts, portion presets, oil and sauces, missed foods.
struct MealEstimateCard: View {
    @Binding var entries: [MealEntry]
    @Binding var meal: Meal
    let date: Date
    let scanId: UUID
    /// What to look out for, above the foods.
    let hint: String
    let onLogged: () -> Void
    let onSkip: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @State private var showSearch = false
    @State private var saving = false
    @State private var error: String?

    private var items: [AnalyzedItem] { entries.map(\.item) }
    private var total: Nutrients { items.map(\.nutrients).sum() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(hint).font(.footnote).foregroundStyle(.secondary)
            ForEach($entries) { $entry in
                MealEntryRow(entry: $entry) { entries.removeAll { $0.id == entry.id } }
                Divider()
            }
            fixes
            Divider()
            summary
            actions
        }
        .padding()
        .disabled(saving)
        .sheet(isPresented: $showSearch) {
            AddFoodView(meal: meal, date: date, onPick: { food, servings in entries.append(MealEntry(food: food, servings: servings)) })
        }
    }

    private var fixes: some View {
        VStack(alignment: .leading, spacing: 12) {
            if entries.count > 1 {
                Menu {
                    ForEach(PortionPreset.allCases) { preset in
                        Button(preset.title) { for i in entries.indices where !entries[i].isAdded { entries[i].apply(preset) } }
                    }
                } label: {
                    Label("Change the whole portion", systemImage: "circle.lefthalf.filled")
                }
            }
            Menu {
                ForEach(AddedFat.all) { fat in
                    Menu(fat.name) {
                        ForEach(AddedFat.amounts.indices, id: \.self) { i in
                            Button(AddedFat.amounts[i].title) {
                                entries.append(MealEntry(fat: fat, tablespoons: AddedFat.amounts[i].tablespoons))
                            }
                        }
                    }
                }
            } label: {
                Label("Add oil, butter or dressing", systemImage: "drop")
            }
            Button { showSearch = true } label: { Label("Add a missed food", systemImage: "plus.circle") }
        }
        .font(.subheadline)
        .tint(Theme.accent2)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Estimated total").font(.headline)
                Spacer()
                Text("\(Int(total.kcal.rounded())) kcal").font(.headline).monospacedDigit()
            }
            Text("P \(Int(total.proteinG.rounded())) g · C \(Int(total.carbsG.rounded())) g · F \(Int(total.fatG.rounded())) g")
                .font(.footnote).foregroundStyle(.secondary)
            VerdictBadge(verdict: app.verdict(name: items.map(\.name).joined(separator: "\n"), item: total, day: logDay),
                         missing: app.missing(items.flatMap { $0.missing ?? [] }, in: items.map(\.nutrients)))
            if items.contains(where: { $0.source == .off }) { OpenFoodFactsCredit() }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Meal", selection: $meal) {
                ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            HStack {
                Button("Skip", role: .cancel, action: onSkip).buttonStyle(.bordered)
                Button { add() } label: { Text(error == nil ? "Add" : "Retry").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .disabled(entries.isEmpty || items.contains { $0.grams <= 0 })
            }
        }
    }

    private func add() {
        guard let userId = Backend.shared.userId, !saving else { return }
        saving = true
        error = nil
        let rows = entries.map { $0.row(userId: userId, date: date, meal: meal, scanId: scanId) }
        Task {
            defer { saving = false }
            do {
                try await app.addLogs(rows)
                onLogged()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct MealEntryRow: View {
    @Binding var entry: MealEntry
    let onRemove: () -> Void

    private var item: AnalyzedItem { entry.item }
    private var unitName: String { item.unit == "ml" ? "Milliliters" : item.unit == "serving" ? "Servings" : "Grams" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.name).font(.subheadline.bold())
                Spacer()
                // The AI can see things that aren't there (a garnish, the plate); let the user drop them.
                Button(action: onRemove) { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(item.name)")
            }
            if item.grams > 0 {
                Text("\(Int(item.nutrients.kcal.rounded())) kcal · \(entry.isAdded ? "added by you" : "\(item.confidence.rawValue) confidence")")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text("Enter the amount, or remove it").font(.footnote).foregroundStyle(Theme.bad)
            }
            HStack {
                TextField(item.unit, text: Binding(get: { entry.amountText }, set: { entry.type($0) }))
                    .accessibilityLabel("\(unitName) of \(item.name)")
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .numberFieldWidth(72)
                    .textFieldStyle(.roundedBorder)
                Text(item.unit).foregroundStyle(.secondary)
                Spacer()
                Menu("Portion") {
                    ForEach(PortionPreset.allCases) { preset in Button(preset.title) { entry.apply(preset) } }
                }
                .font(.subheadline)
                .tint(Theme.accent2)
                .accessibilityLabel("Portion of \(item.name)")
            }
        }
    }
}
