import NutraCore
import SwiftUI

/// Every ingredient with the food, weight and certainty the app came up with, to fix before the recipe is saved.
struct RecipeImportReview: View {
    @Bindable var model: RecipeImportModel
    @Binding var saving: Bool
    let onDone: () -> Void

    @State private var error: String?
    @State private var savedWithoutExtras = false

    private var canSave: Bool {
        !saving && !model.isSearching && !model.name.allSatisfy(\.isWhitespace) && !model.counted.isEmpty
    }

    var body: some View {
        Form {
            recipeSection
            ingredients
            if !model.counted.isEmpty { nutrition }
            if let error { Section { InlineError(message: error) { save() } } }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(!canSave) }
        }
        .alert("Recipe saved", isPresented: $savedWithoutExtras) {
            Button("OK", action: onDone)
        } message: {
            Text("The server can't keep the link and the ingredients that aren't counted yet, so the recipe doesn't show those.")
        }
    }

    private var recipeSection: some View {
        Section {
            TextField("Name", text: $model.name).accessibilityIdentifier("recipe-import-name")
            Stepper(value: $model.servings, in: 1...100) {
                Text("Makes \(model.servings) \(model.servings == 1 ? "serving" : "servings")")
            }
            if let source = model.source {
                Link(destination: source) { Label(RecipeLink.site(of: source), systemImage: "safari") }
                    .accessibilityHint("Opens the recipe in your browser")
            }
        } footer: {
            if model.servingsUnknown {
                Text("The recipe doesn't say how many servings it makes, so set that here.").foregroundStyle(Theme.moderation)
            }
        }
    }

    private var ingredients: some View {
        Section {
            if let searchError = model.searchError {
                InlineError(message: "Some foods couldn't be looked up. " + searchError) { model.lookUp() }
            }
            ForEach(model.lines) { line in
                NavigationLink { RecipeImportLineView(model: model, id: line.id) } label: { RecipeImportRow(line: line) }
                    .swipeActions {
                        Button(line.isSkipped ? "Count" : "Skip", systemImage: line.isSkipped ? "plus" : "minus") {
                            model.setSkipped(line.id, !line.isSkipped)
                        }
                        .tint(line.isSkipped ? Theme.accent2 : Theme.moderation)
                    }
            }
        } header: {
            Text("\(model.counted.count) of \(model.lines.count) ingredients counted")
        } footer: {
            Text((model.leftOut > 0 ? "\(model.leftOut) more ingredients didn't fit. " : "")
                 + "Foods and weights are the app's best guess from the text. Tap an ingredient to change either one.")
        }
    }

    private var nutrition: some View {
        let foods = model.counted
        let left = model.notCounted
        return Section {
            if !left.isEmpty {
                Label {
                    Text(verbatim: left.count == 1 ? "1 ingredient isn't counted here: \(left[0])" : "\(left.count) ingredients aren't counted here: \(left.joined(separator: "; "))")
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                }
                .font(.footnote).foregroundStyle(Theme.moderation)
            }
            NutritionLabel(nutrients: model.perServing)
            if model.hidesMinerals {
                Text("Potassium and phosphorus stay unknown while an ingredient isn't counted.").font(.footnote).foregroundStyle(.secondary)
            }
            MineralGaps(foods: foods.map(\.perServing))
            if let note = MissingNutrients.note(foods.flatMap { $0.missing ?? [] }) {
                Label(note, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Theme.moderation)
            }
        } header: {
            Text("Estimated nutrition per serving")
        } footer: {
            Text("For an allergy or celiac disease, go by the recipe and the labels of what you use, not by these matches.")
        }
    }

    private func save() {
        guard canSave, let userId = Backend.shared.userId else { return }
        let row = model.row(userId: userId)
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                let saved = try await FoodLibrary.shared.save(row, isNew: true)
                if saved == row { onDone() } else { savedWithoutExtras = true }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct RecipeImportRow: View {
    let line: RecipeImportModel.Line

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(line.parsed.text)
            if let food = line.counted {
                Text(verbatim: "\(food.name) · \(line.isChecked ? "" : "about ")\(food.amount) · \(Int(food.total.kcal.rounded())) kcal")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            RecipeImportBadge(line: line)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How sure the app is, or why a line isn't counted. In words too, not just a color.
struct RecipeImportBadge: View {
    let line: RecipeImportModel.Line

    var body: some View {
        switch line.status {
        case .counted where line.isChecked: badge("Checked by you", "checkmark.circle.fill", Theme.accent2)
        case .counted: confidence
        case .looking: badge("Looking up", "magnifyingglass", .secondary)
        case .water: badge("Water has no calories", "drop", .secondary)
        case .skipped: badge("Not counted: skipped", "minus.circle", .secondary)
        case .noFood: badge("Not counted: no food found", "exclamationmark.triangle", Theme.moderation)
        case .noAmount: badge("Not counted: amount not known", "exclamationmark.triangle", Theme.moderation)
        }
    }

    private var confidence: some View {
        switch line.confidence {
        case .good: return badge(line.confidence.title, "checkmark.circle", Theme.accent2)
        case .check: return badge(line.confidence.title, "exclamationmark.circle", Theme.moderation)
        case .unsure: return badge(line.confidence.title, "questionmark.circle", Theme.moderation)
        }
    }

    private func badge(_ text: String, _ image: String, _ color: Color) -> some View {
        Label(text, systemImage: image).font(.footnote).foregroundStyle(color)
    }
}
