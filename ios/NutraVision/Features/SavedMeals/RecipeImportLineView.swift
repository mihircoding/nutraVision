import NutraCore
import SwiftUI

/// One imported ingredient: another food, another amount, or leave it out.
@MainActor
struct RecipeImportLineView: View {
    let model: RecipeImportModel
    let id: UUID

    @State private var gramsText: String
    @State private var picking = false

    init(model: RecipeImportModel, id: UUID) {
        self.model = model
        self.id = id
        _gramsText = State(initialValue: Self.text(model.line(id)?.grams))
    }

    private static func text(_ grams: Double?) -> String {
        grams.map { $0.formatted(.number.precision(.fractionLength(0...($0 < 10 ? 1 : 0))).grouping(.never)) } ?? ""
    }

    private var typedGrams: Binding<String> {
        Binding(get: { gramsText }, set: { new in
            guard new != gramsText else { return }
            gramsText = new
            model.setGrams(id, NumberInput.parse(new, in: NumberInput.grams).flatMap { $0 > 0 ? $0 : nil })
        })
    }

    var body: some View {
        if let line = model.line(id) {
            Form {
                Section("In the recipe") {
                    Text(line.parsed.text)
                    RecipeImportBadge(line: line)
                    Toggle("Count this ingredient", isOn: Binding(get: { !line.isSkipped }, set: { model.setSkipped(id, !$0) }))
                }
                if !line.isSkipped {
                    foodSection(line)
                    if line.food != nil { amountSection(line) }
                    if let food = line.counted {
                        Section("Nutrition for this amount") { NutritionLabel(nutrients: food.total) }
                    }
                }
            }
            .navigationTitle("Ingredient")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .sheet(isPresented: $picking) {
                AddFoodView(meal: MealSlot.meal(at: Date()), date: Date(), onPickFood: { choose($0) })
            }
        }
    }

    private func foodSection(_ line: RecipeImportModel.Line) -> some View {
        Section("Food") {
            if let food = line.food {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name)
                    if let brand = food.brand { Text(brand).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            Button(line.food == nil ? "Choose a food" : "Choose another food", systemImage: "magnifyingglass") { picking = true }
            let others = line.results.filter { $0.sourceRef != line.food?.sourceRef }
            if !others.isEmpty {
                DisclosureGroup("Other matches") {
                    ForEach(others) { item in
                        Button { choose(SavedFood(item: item, servings: 1, source: .search)) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).foregroundStyle(Color.primary)
                                Text([item.brand, item.servingDesc, "\(Int(item.perServing.kcal.rounded())) kcal"].compactMap { $0 }.joined(separator: " · "))
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func amountSection(_ line: RecipeImportModel.Line) -> some View {
        Section {
            if line.each != nil {
                HStack {
                    Text("Amount")
                    Spacer()
                    TextField(line.unit, text: typedGrams)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                        .accessibilityLabel(line.unit == "ml" ? "Amount in milliliters" : "Amount in grams")
                        .accessibilityIdentifier("recipe-import-grams")
                    Text(line.unit).foregroundStyle(.secondary)
                }
            } else {
                Stepper(value: Binding(get: { line.servings ?? 1 }, set: { model.setServings(id, $0) }), in: 0.25...100, step: 0.25) {
                    Text("\((line.servings ?? 1).formatted(.number.precision(.fractionLength(0...2)))) × \(line.food?.servingDesc ?? "")")
                }
            }
        } footer: {
            if line.each != nil {
                Text(line.grams == nil ? "The recipe doesn't say how much this weighs. Until you fill it in, this ingredient isn't counted."
                     : "For the whole recipe, not one serving.")
            }
        }
    }

    private func choose(_ food: SavedFood) {
        model.choose(food, for: id)
        gramsText = Self.text(model.line(id)?.grams)
    }
}
