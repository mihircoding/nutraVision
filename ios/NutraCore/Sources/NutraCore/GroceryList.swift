import Foundation

/// Where to find it in the shop, in the order most shops are walked.
public enum Aisle: String, CaseIterable, Identifiable, Sendable {
    case produce, meatAndFish, dairyAndEggs, grains, cansAndBeans, nutsAndSeeds, oilsAndSpices, other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .produce: return "Fruit & vegetables"
        case .meatAndFish: return "Meat & fish"
        case .dairyAndEggs: return "Dairy, eggs & tofu"
        case .grains: return "Bread, rice & pasta"
        case .cansAndBeans: return "Cans & beans"
        case .nutsAndSeeds: return "Nuts & seeds"
        case .oilsAndSpices: return "Oils, spices & baking"
        case .other: return "Other"
        }
    }
}

/// How something is sold.
enum ShopSize: Sendable {
    /// Usable grams in one: "onion", "onions".
    case each(Double, String, String)
    /// By weight, from a counter or in packs of any size.
    case weight
}

public struct GroceryItem: Identifiable, Equatable, Sendable {
    /// `RecipeFood.fdcId`
    public let id: Int
    public let name: String
    public let aisle: Aisle
    /// What the recipes use.
    public let grams: Double
    /// "2 medium", "1 1/4 lb"
    public let buy: String

    /// "Uses 320 g"; nil when that is what `buy` says already.
    public var uses: String? {
        let text = grams < 10 ? "under 10 g" : "\(Int(grams.rounded())) g"
        return buy == text ? nil : "Recipes use \(text)"
    }
}

public enum GroceryList {
    /// Everything the batches need, added up across recipes. `pounds` is for shops that weigh in pounds.
    public static func items(for batches: [CookedBatch], pounds: Bool) -> [GroceryItem] {
        var grams: [Int: Double] = [:]
        var foods: [RecipeFood] = []
        for batch in batches {
            guard let recipe = RecipeLibrary.recipe(id: batch.recipeId) else { continue }
            for item in recipe.ingredients {
                if grams[item.food.fdcId] == nil { foods.append(item.food) }
                grams[item.food.fdcId, default: 0] += item.grams * Double(batch.toCook) / Double(recipe.servings)
            }
        }
        return foods.map { food in
            let total = grams[food.fdcId] ?? 0
            let (aisle, size) = GroceryShelf.place(food)
            return GroceryItem(id: food.fdcId, name: food.name, aisle: aisle, grams: total,
                               buy: text(total, size, pounds: pounds))
        }
        .sorted { $0.name < $1.name }
    }

    /// The batches still to shop for: not cooked yet, with a meal left on `firstDay` or later.
    public static func batches(in foods: [PlannedFood], from firstDay: Int) -> [CookedBatch] {
        let byId = Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return CookedBatch.all(in: foods).filter { batch in
            let meals = batch.foodIds.compactMap { byId[$0] }
            return meals.first?.eaten == false && meals.contains { !$0.eaten && $0.day >= firstDay }
        }
    }

    /// For a message or a note: a heading per aisle and a line per item.
    public static func text(title: String, items: [GroceryItem], own: [String]) -> String {
        var blocks = [title]
        for aisle in Aisle.allCases {
            let lines = items.filter { $0.aisle == aisle }.map { "- \($0.name): \($0.buy)" }
                + (aisle == .other ? own.map { "- \($0)" } : [])
            if !lines.isEmpty { blocks.append(([aisle.title] + lines).joined(separator: "\n")) }
        }
        return blocks.joined(separator: "\n\n")
    }

    /// Rounded up to what can be bought. Up to a tenth of a piece short is fine: no second onion for 5 grams.
    static func text(_ grams: Double, _ size: ShopSize, pounds: Bool) -> String {
        switch size {
        case .each(let one, let name, let names):
            let count = max(Int((grams / one - 0.1).rounded(.up)), 1)
            return count == 1 ? "1 \(name)" : "\(count) \(names)"
        case .weight where pounds:
            let quarters = max(((grams / 453.6 - 0.02) * 4).rounded(.up), 1)
            return KitchenAmount.text(quarters / 4) + " lb"
        case .weight:
            let rounded = max(((grams / 50 - 0.05).rounded(.up)) * 50, 50)
            return rounded < 1000 ? "\(Int(rounded)) g" : String(format: "%g kg", rounded / 1000)
        }
    }
}
