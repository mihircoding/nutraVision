import Foundation

/// One of the person's own recipes or saved meals, for the grocery list.
public struct OwnDish: Sendable {
    public struct Food: Sendable {
        public var name: String
        public var brand: String?
        /// What one serving of it is: "1 slice", "100 g".
        public var servingDesc: String
        public var servingGrams: Double?
        /// How many of those go in the dish.
        public var servings: Double
        /// Where it's from: a USDA id, one of the app's recipes or another own dish.
        public var ref: String?

        public init(name: String, brand: String? = nil, servingDesc: String, servingGrams: Double?, servings: Double, ref: String? = nil) {
            self.name = name
            self.brand = brand
            self.servingDesc = servingDesc
            self.servingGrams = servingGrams
            self.servings = servings
            self.ref = ref
        }
    }

    /// How many servings its foods make; 1 for a meal.
    public var servings: Double
    public var foods: [Food]

    public init(servings: Double, foods: [Food]) {
        self.servings = servings
        self.foods = foods
    }
}

/// Adds up what the dishes need, food by food.
struct GroceryNeeds {
    static let recipePrefix = "recipe:"

    private struct Need {
        var name: String
        var appFood: RecipeFood?
        /// One of the app's recipes uses it, so the name is ours: it can say "certified gluten-free", which matters there.
        var isFromApp: Bool
        var amount: Double
        /// "g", "ml", or what a serving is for a food without a weight.
        var unit: String
    }

    let own: [String: OwnDish]
    private var needs: [Int: Need] = [:]

    init(own: [String: OwnDish]) { self.own = own }

    mutating func add(_ id: String, servings: Double, depth: Int) {
        if let dish = own[id] {
            // A recipe can hold another one; five deep is more than enough, and it stops two that hold each other.
            guard depth < 5, dish.servings > 0 else { return }
            for food in dish.foods { add(food, times: servings / dish.servings, depth: depth) }
        } else if let recipe = RecipeLibrary.recipe(id: id) {
            for item in recipe.ingredients {
                let need = Need(name: item.food.name, appFood: item.food, isFromApp: true, amount: 0, unit: "g")
                add(item.grams * servings / Double(recipe.servings), of: need, id: item.food.fdcId)
            }
        }
    }

    private mutating func add(_ food: OwnDish.Food, times: Double, depth: Int) {
        let servings = food.servings * times
        guard servings.isFinite, servings > 0 else { return }
        if let ref = food.ref {
            let recipeId = ref.hasPrefix(Self.recipePrefix) ? String(ref.dropFirst(Self.recipePrefix.count)) : ref
            if own[ref] != nil { return add(ref, servings: servings, depth: depth + 1) }
            if ref != recipeId, RecipeLibrary.recipe(id: recipeId) != nil { return add(recipeId, servings: servings, depth: depth + 1) }
        }
        let isMl = AmountUnit.of(servingDesc: food.servingDesc) == "ml"
        let each = food.servingGrams.flatMap { $0 > 0 ? $0 : nil }
        let unit = each == nil ? food.servingDesc.lowercased() : isMl ? "ml" : "g"
        if unit == "g", let same = Self.appFood(food) {
            add(servings * (each ?? 0), of: Need(name: food.name, appFood: same, isFromApp: false, amount: 0, unit: unit), id: same.fdcId)
        } else {
            let id = Self.stableId(FoodKey.of(name: food.name, brand: food.brand) + "\u{1F}" + unit)
            add(servings * (each ?? 1), of: Need(name: food.name, appFood: nil, isFromApp: false, amount: 0, unit: unit), id: id)
        }
    }

    private mutating func add(_ amount: Double, of new: Need, id: Int) {
        var need = needs[id] ?? new
        if new.isFromApp { (need.name, need.isFromApp) = (new.name, true) }
        need.amount += amount
        needs[id] = need
    }

    /// The app's food, if this is the same one: by its USDA id, or else by its whole name. Brands are their own thing.
    private static func appFood(_ food: OwnDish.Food) -> RecipeFood? {
        if let id = food.ref.flatMap(Int.init), let same = RecipeLibrary.foods.first(where: { $0.fdcId == id }) { return same }
        guard food.brand == nil, let known = IngredientFoods.exact(food.name), !known.isUsualKind else { return nil }
        return known.food
    }

    /// The same on every launch, unlike `hashValue`: ticks are remembered by it. Negative, so it's never a USDA id.
    static func stableId(_ text: String) -> Int {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return -Int(hash >> 2) - 1
    }

    // MARK: The list

    func items(pounds: Bool) -> [GroceryItem] {
        needs.map { id, need in
            if let food = need.appFood, GroceryShelf.lists(food) {
                let (aisle, size) = GroceryShelf.place(food)
                return GroceryItem(id: id, name: need.name, aisle: aisle, grams: need.amount, buy: GroceryList.text(need.amount, size, pounds: pounds))
            }
            return GroceryItem(id: id, name: need.name, aisle: Self.aisle(need.name), grams: need.amount,
                               buy: Self.text(need, pounds: pounds), isWeighed: need.unit == "g")
        }
        .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    /// As much as the recipes use: we don't know how it's sold.
    private static func text(_ need: Need, pounds: Bool) -> String {
        let amount = need.amount
        switch need.unit {
        case "ml": return amount < 1000 ? "\(Int(max(amount.rounded(), 1))) ml" : String(format: "%g L", (amount / 100).rounded() / 10)
        case "g" where amount < 10: return "under 10 g"
        case "g" where !pounds || amount < 28: return amount < 1000 ? "\(Int(amount.rounded())) g" : String(format: "%g kg", (amount / 50).rounded(.up) / 20)
        case "g" where amount < 440: return "\(Int((amount / 28.35).rounded(.up))) oz"
        case "g": return GroceryList.text(amount, .weight, pounds: true)
        default: return need.unit.isEmpty || need.unit == "1 serving" ? "\(String(format: "%g", (amount * 4).rounded(.up) / 4)) servings"
            : String(format: "%g", (amount * 4).rounded(.up) / 4) + " × " + need.unit
        }
    }

    /// "Cheese, cheddar" is found as "cheddar cheese". Anything else goes under Other.
    private static func aisle(_ name: String) -> Aisle {
        let parts = name.split(separator: ",").map(String.init)
        let tries = [name, parts.prefix(2).reversed().joined(separator: " "), parts.first ?? name]
        for text in tries {
            guard let found = IngredientFoods.exact(text) else { continue }
            return found.aisle ?? found.food.map { GroceryShelf.place($0).0 } ?? .other
        }
        return .other
    }
}
