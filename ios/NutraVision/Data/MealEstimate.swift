import Foundation
import NutraCore
import Supabase

extension Backend {
    /// Finds the foods in a typed meal. Sends the text and nothing else.
    func analyzeText(_ text: String) async throws -> AnalyzeResult {
        try await run { () async throws -> AnalyzeResult in
            do {
                return try await client.functions.invoke("analyze-text", options: .init(body: [
                    "text": MealText.clipped(text, to: MealText.descriptionLimit),
                ]))
            } catch FunctionsError.httpError(let code, _) where code == 404 {
                throw BackendError.message("Describing a meal isn't available on the server yet. Please try again later.")
            }
        }
    }

    /// A photo with what the person typed about it, such as "fried in butter".
    func analyzePhoto(jpeg: Data, note: String) async throws -> AnalyzeResult {
        let note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else { return try await analyzePhoto(jpeg: jpeg) }
        return try await run {
            try await client.functions.invoke("analyze-food", options: .init(body: [
                "image_base64": jpeg.base64EncodedString(),
                "media_type": "image/jpeg",
                "note": MealText.clipped(note, to: MealText.noteLimit),
            ]))
        }
    }
}

/// A food in a meal that is being checked: one the AI found, or one the person added to it.
struct MealEntry: Identifiable, Equatable {
    private(set) var item: AnalyzedItem
    private(set) var amountText: String
    /// The values as found: edits rescale from here, so rounding never compounds.
    private let base: AnalyzedItem
    /// Nil for the AI's foods.
    private let food: FoodItem?
    private let servings: Double

    var id: UUID { base.id }
    var isAdded: Bool { food != nil }

    init(scanned item: AnalyzedItem) {
        self.init(item, food: nil, servings: 1)
    }

    init(food: FoodItem, servings: Double) {
        // Without a weight, the amount is counted in servings.
        let item = AnalyzedItem(name: food.name, grams: (food.servingGrams ?? 1) * servings, confidence: .high, source: food.source,
                                sourceRef: food.sourceRef, nutrients: food.perServing.scaled(by: servings), missing: food.missing,
                                unit: food.servingGrams == nil ? "serving" : AmountUnit.of(servingDesc: food.servingDesc))
        self.init(item, food: food, servings: servings)
    }

    init(fat: AddedFat, tablespoons: Double) {
        self.init(food: FoodItem(name: fat.name, brand: nil, source: .usda, sourceRef: String(fat.fdc), servingDesc: "1 tbsp",
                                 servingGrams: fat.gramsPerTablespoon, perServing: fat.nutrients(tablespoons: 1)), servings: tablespoons)
    }

    private init(_ item: AnalyzedItem, food: FoodItem?, servings: Double) {
        self.item = item
        base = item
        self.food = food
        self.servings = servings
        amountText = Self.text(item.grams, unit: item.unit)
    }

    private static func text(_ amount: Double, unit: String) -> String {
        unit == "serving" ? String(format: "%g", amount) : String(Int(amount.rounded()))
    }

    /// 0 for anything that isn't an amount: the field no longer shows the last one, and 0 can't be added.
    mutating func type(_ text: String) {
        amountText = text
        set(NumberInput.parse(text, in: NumberInput.grams) ?? 0)
    }

    mutating func apply(_ preset: PortionPreset) {
        let amount = min(base.grams * preset.rawValue, NumberInput.grams.upperBound)
        amountText = Self.text(amount, unit: item.unit)
        set(amount)
    }

    private mutating func set(_ amount: Double) {
        item.grams = amount
        item.nutrients = base.grams > 0 ? base.nutrients.scaled(by: amount / base.grams) : .zero
    }

    func row(userId: UUID, date: Date, meal: Meal, scanId: UUID) -> FoodLogRow {
        guard let food else {
            // The database has no source of its own for a typed meal: like a menu dish, it's saved as an AI scan.
            return FoodLogRow(analyzed: item, userId: userId, date: date, meal: meal, source: .photoAI, scanId: scanId)
        }
        // The user's own foods come with their row id, and their recipes with a reference to it.
        let own = UUID(uuidString: food.sourceRef) != nil || SavedMealRow.id(ofRef: food.sourceRef) != nil
        let source: FoodSource = own ? .manual : .search
        return FoodLogRow(item: food, userId: userId, date: date, meal: meal, servings: servings * item.grams / base.grams, source: source)
    }
}
