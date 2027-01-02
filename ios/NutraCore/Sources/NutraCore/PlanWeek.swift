import Foundation

/// Seven local days, from the first day of the week where the person lives.
public struct PlanWeek: Equatable, Sendable {
    public static let length = 7
    /// Each day's start.
    public let days: [Date]
    /// The same days as they are stored, "yyyy-MM-dd".
    public let keys: [String]

    public init(containing date: Date, calendar: Calendar = .current) {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        days = (0..<Self.length).map { calendar.date(byAdding: .day, value: $0, to: start) ?? start }
        keys = days.map { DayKey.key(for: $0, calendar: calendar) }
    }

    public func moved(byWeeks weeks: Int, calendar: Calendar = .current) -> PlanWeek {
        let day = calendar.date(byAdding: .day, value: weeks * Self.length, to: days[0]) ?? days[0]
        return PlanWeek(containing: day, calendar: calendar)
    }
}

/// One thing in the plan, as the logic here sees it.
public struct PlannedFood: Equatable, Sendable {
    public var id: UUID
    /// 0 is the first day of the week.
    public var day: Int
    public var meal: Meal
    /// One of the app's recipes; nil for anything else.
    public var recipeId: String?
    public var servings: Double
    /// For all its servings; nil when nobody knows.
    public var nutrition: Nutrients?
    public var eaten: Bool

    public init(id: UUID = UUID(), day: Int, meal: Meal, recipeId: String?, servings: Double, nutrition: Nutrients?,
                eaten: Bool = false) {
        self.id = id
        self.day = day
        self.meal = meal
        self.recipeId = recipeId
        self.servings = servings
        self.nutrition = nutrition
        self.eaten = eaten
    }

    public init(recipe: HomeRecipe, day: Int, meal: Meal, servings: Double) {
        self.init(day: day, meal: meal, recipeId: recipe.id, servings: servings,
                  nutrition: recipe.perServing.scaled(by: servings))
    }
}

/// A recipe cooked once and eaten in one or more meals. It follows from the plan, so moving a meal keeps it right.
public struct CookedBatch: Equatable, Sendable {
    /// Cooked food keeps 3 to 4 days in the fridge (USDA).
    public static let keepsDays = 3

    public let recipeId: String
    public let day: Int
    /// The meal it is cooked for, then the ones that eat what is left.
    public internal(set) var foodIds: [UUID]
    public internal(set) var servings: Double
    /// How much more the recipe, made as written, still has.
    var left: Double

    /// Whole servings to cook.
    public var toCook: Int { max(Int((servings - 0.01).rounded(.up)), 1) }

    /// The batches behind a week's meals, in the order they are cooked. `own` has the servings of the person's own dishes.
    public static func all(in foods: [PlannedFood], own: [String: Double] = [:]) -> [CookedBatch] {
        let order = Dictionary(uniqueKeysWithValues: Meal.allCases.enumerated().map { ($1, $0) })
        let sorted = foods.enumerated().sorted { a, b in
            (a.element.day, order[a.element.meal] ?? 0, a.offset) < (b.element.day, order[b.element.meal] ?? 0, b.offset)
        }.map(\.element)
        var out: [CookedBatch] = []
        for food in sorted {
            guard let id = food.recipeId, food.servings > 0,
                  let size = own[id] ?? RecipeLibrary.recipe(id: id).map({ Double($0.servings) }), size > 0 else { continue }
            if let i = out.lastIndex(where: { $0.recipeId == id }), out[i].left >= food.servings - 0.001,
               food.day - out[i].day <= keepsDays {
                out[i].foodIds.append(food.id)
                out[i].servings += food.servings
                out[i].left -= food.servings
            } else {
                let made = (food.servings / size).rounded(.up) * size
                out.append(CookedBatch(recipeId: id, day: food.day, foodIds: [food.id], servings: food.servings,
                                       left: made - food.servings))
            }
        }
        return out
    }
}

/// What someone chose to keep off their plate. Only ever kept on their phone.
public struct FoodsToAvoid: Codable, Equatable, Sendable {
    public var allergens: Set<Allergen>
    /// `RecipeFood.fdcId`
    public var foodIds: Set<Int>

    public init(allergens: Set<Allergen> = [], foodIds: Set<Int> = []) {
        self.allergens = allergens
        self.foodIds = foodIds
    }

    public var isEmpty: Bool { allergens.isEmpty && foodIds.isEmpty }

    public static let note = "This goes by the ingredients in our recipes. Brands differ, and traces can get in where food is made or cooked, so NutraVision can't guarantee that a dish is free of an allergen. Check every label."

    /// What the recipe has of these: "milk", "Onion".
    public func found(in recipe: HomeRecipe) -> [String] {
        recipe.allergens.filter(allergens.contains).map(\.title)
            + recipe.ingredients.map(\.food).filter { foodIds.contains($0.fdcId) }.map(\.name)
    }

    /// "2 allergens, 1 food"
    public var summary: String {
        var parts: [String] = []
        if !allergens.isEmpty { parts.append(allergens.count == 1 ? "1 allergen" : "\(allergens.count) allergens") }
        if !foodIds.isEmpty { parts.append(foodIds.count == 1 ? "1 food" : "\(foodIds.count) foods") }
        return parts.isEmpty ? "Nothing" : parts.joined(separator: ", ")
    }
}

extension RecipeLibrary {
    /// Every ingredient of the recipes once, by name.
    public static let foods: [RecipeFood] = {
        var seen = Set<Int>()
        return all.flatMap(\.ingredients).map(\.food).filter { seen.insert($0.fdcId).inserted }
            .sorted { $0.name < $1.name }
    }()
}
