import NutraCore
import SwiftUI

struct FoodDetailView: View {
    let item: FoodItem
    let meal: Meal
    let date: Date
    /// How the log row records where the food came from.
    var source: FoodSource = .search
    /// Called after a successful add; the Add Food sheet uses it to close itself.
    var onLogged: (() -> Void)?
    /// Pick mode (plan editor): the button says Choose and reports the food and servings instead of logging.
    var onPick: ((FoodItem, Double) -> Void)?

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @Environment(\.dismiss) private var dismiss

    private enum Unit: Hashable { case labeled, hundredG, grams }
    @State private var unit = Unit.labeled
    @State private var servings = 1.0
    @State private var gramsText = ""
    @State private var selectedMeal: Meal
    @State private var error: String?
    @State private var saving = false
    @State private var starring = false

    private var library: FoodLibrary { .shared }

    /// `servings` is the portion to start with.
    init(item: FoodItem, meal: Meal, date: Date, source: FoodSource = .search, servings: Double = 1, onLogged: (() -> Void)? = nil,
         onPick: ((FoodItem, Double) -> Void)? = nil) {
        self.item = item
        self.meal = meal
        self.date = date
        self.source = source
        self.onLogged = onLogged
        self.onPick = onPick
        _selectedMeal = State(initialValue: meal)
        _servings = State(initialValue: servings)
        _gramsText = State(initialValue: item.servingGrams.map { String(Int(($0 * servings).rounded())) } ?? "")
    }

    /// Multiples of the labeled serving; what the log row stores as `servings`.
    private var factor: Double {
        switch unit {
        case .labeled: return servings
        case .hundredG: return servings * 100 / (item.servingGrams ?? 100)
        case .grams: return (NumberInput.parse(gramsText, in: NumberInput.grams) ?? 0) / (item.servingGrams ?? 100)
        }
    }

    private var measure: String { AmountUnit.of(servingDesc: item.servingDesc) }
    private var measureName: String { measure == "ml" ? "Milliliters" : "Grams" }

    private var total: Nutrients { item.perServing.scaled(by: factor) }

    var body: some View {
        Form {
            Section {
                Text(item.name).font(.headline)
                if let brand = item.brand { Text(brand).foregroundStyle(.secondary) }
            }
            Section("Amount") {
                // 100 g and grams need the labeled serving's weight to convert.
                Picker("Serving", selection: $unit) {
                    Text(item.servingDesc).tag(Unit.labeled)
                    if item.servingGrams != nil {
                        Text("100 \(measure)").tag(Unit.hundredG)
                        Text(measureName).tag(Unit.grams)
                    }
                }
                if unit == .grams {
                    HStack {
                        Text(measureName)
                        Spacer()
                        TextField(measure, text: $gramsText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .numberFieldWidth(80)
                    }
                } else {
                    Stepper(value: $servings, in: min(0.25, servings)...max(100, servings), step: 0.25) {
                        Text("Servings: \(servings, format: .number.precision(.fractionLength(0...2)))")
                    }
                }
                if onPick == nil {
                    Picker("Meal", selection: $selectedMeal) {
                        ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }
            Section("Nutrition") {
                NutritionLabel(nutrients: total)
                if item.source == .off { OpenFoodFactsCredit() }
            }
            Section("Fit for you") {
                VerdictBadge(verdict: app.verdict(name: library.verdictName(item.name, ref: item.sourceRef), item: total, day: logDay),
                             missing: app.missing(item.missing ?? [], in: [item.perServing]))
            }
            Section {
                if let error {
                    Text(error).foregroundStyle(Theme.bad).font(.footnote)
                }
                Button {
                    add()
                } label: {
                    Text(onPick != nil ? "Choose" : error == nil ? "Add" : "Retry").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(saving || factor <= 0)
            }
        }
        .navigationTitle("Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // No star until it's known which foods have one, or while the server has no favorites yet.
            if library.favorites != nil {
                ToolbarItem(placement: .primaryAction) { star }
            }
        }
        .task { if library.favorites == nil { try? await library.loadFavorites() } }
        .task { if SavedMealRow.id(ofRef: item.sourceRef) != nil, library.meals == nil { try? await library.loadMeals() } }
    }

    private var star: some View {
        let food = SavedFood(item: item, servings: 1, source: source)
        let isFavorite = library.isFavorite(food.key)
        return Button {
            starring = true
            error = nil
            Task {
                defer { starring = false }
                do { try await library.setFavorite(food, !isFavorite) } catch { self.error = error.localizedDescription }
            }
        } label: {
            Image(systemName: isFavorite ? "star.fill" : "star")
        }
        .disabled(starring)
        .accessibilityLabel(isFavorite ? "Remove from favorites" : "Add to favorites")
    }

    private func add() {
        if let onPick {
            onPick(item, factor)
            if let onLogged { onLogged() } else { dismiss() }
            return
        }
        guard let userId = Backend.shared.userId else { return }
        saving = true
        error = nil
        let row = FoodLogRow(item: item, userId: userId, date: date, meal: selectedMeal, servings: factor, source: source)
        Task {
            defer { saving = false }
            do {
                try await app.addLogs([row])
                if let onLogged { onLogged() } else { dismiss() }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
