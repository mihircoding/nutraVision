import Foundation

/// How sure the app is about a food or a weight it picked for a line.
public enum MatchConfidence: Int, Comparable, Sendable {
    case unsure, check, good

    public static func < (l: Self, r: Self) -> Bool { l.rawValue < r.rawValue }

    public var title: String {
        switch self {
        case .good: return "Good match"
        case .check: return "Please check"
        case .unsure: return "Not sure"
        }
    }
}

/// An estimate of what a line's amount weighs.
public struct IngredientWeight: Equatable, Sendable {
    public var grams: Double
    public var confidence: MatchConfidence
}

/// A food the app knows without a search.
public struct KnownIngredient: Sendable {
    public let name: String
    public let fdcId: Int
    public let per100g: Nutrients
    public let confidence: MatchConfidence
}

/// A search result, as far as picking one goes.
public struct IngredientCandidate: Sendable {
    public var name: String
    public var isBranded: Bool

    public init(name: String, isBranded: Bool) {
        self.name = name
        self.isBranded = isBranded
    }
}

extension IngredientLine {
    /// Water has no calories, so there is nothing to count.
    public var isWater: Bool { IngredientFoods.isWater(food) }

    private var hasWord: (Set<String>) -> Bool {
        let words = Set(IngredientName.words(text))
        return { !words.isDisjoint(with: $0) }
    }

    private var entry: IngredientFood? {
        (isCanned ? IngredientFoods.exact("canned " + food) : nil) ?? IngredientFoods.exact(food)
    }

    // MARK: Weight

    /// Nil when nobody could tell, as for "salt to taste". The app then asks instead of counting 0.
    public var weight: IngredientWeight? {
        guard let count, count > 0 else { return nil }
        let exact = entry
        let known = exact ?? IngredientFoods.similar(food)
        var found: IngredientWeight?
        if let grams {
            found = .init(grams: grams, confidence: .good)
        } else if let milliliters {
            if let cup = known?.cup {
                found = .init(grams: milliliters / IngredientUnit.cup * cup, confidence: exact == nil ? .check : .good)
            } else if case .volume(let one)? = unit, [1, 10, 100, 1000, 29.57].contains(one) {
                found = .init(grams: milliliters, confidence: .unsure)  // measured as a liquid, and most weigh about what water does
            }
        } else if case .volume(let one)? = unit, let cup = known?.cup {
            found = .init(grams: count * one / IngredientUnit.cup * cup, confidence: exact == nil ? .check : .good)
        } else if case .piece(let name)? = unit, let one = exact?.pieces[name] {
            found = .init(grams: count * one, confidence: unit?.isPack == true ? .unsure : .check)
        } else if unit == nil || unit == .piece("piece"), let one = exact?.each {
            let isEgg = exact?.names.first?.hasPrefix("egg") == true
            let factor: Double
            switch size {
            case .small?: factor = isEgg ? 0.76 : 0.7
            case .medium?: factor = isEgg ? 0.88 : 1
            case .large?: factor = isEgg ? 1 : 1.3
            case .extraLarge?: factor = isEgg ? 1.12 : 1.5
            case nil: factor = 1
            }
            found = .init(grams: count * one * factor, confidence: isEgg ? .good : .check)
        }
        guard var weight = found, weight.grams > 0, weight.grams <= 20_000 else { return nil }
        if isDrained, unit == .piece("can"), exact?.names.contains(where: { $0.contains("beans") }) == true {
            weight = .init(grams: weight.grams * 0.6, confidence: .check)
        }
        // "1 cup rice, cooked" can be either.
        let isCooked = hasWord(["cooked"]) && !IngredientName.words(food).contains("cooked")
        let hasBone = text.lowercased().contains("bone-in")
        if unit == .volume(118) || hasBone || isRange || isLoose || isCooked { weight.confidence = min(weight.confidence, .check) }
        return weight
    }

    /// Whether a recipe's potassium and phosphorus are unknown without these lines. Plain salt and pepper hardly have any.
    public static func hidesMinerals(_ uncounted: [String]) -> Bool {
        let seasoning: Set = ["salt", "pepper", "black", "white", "ground", "kosher", "sea", "table", "coarse", "fine", "cracked", "flaky", "and", "more"]
        return uncounted.contains { line in
            let words = IngredientName.key(IngredientLine(line).food).split(separator: " ").map(String.init)
            return words.isEmpty || !seasoning.isSuperset(of: words)
        }
    }

    // MARK: Food

    /// One of the app's own USDA foods, when the line surely means it.
    public var known: KnownIngredient? {
        // In a can, cooked or salted it's another food, wherever the line says so.
        guard !hasWord(["canned", "cooked", "salted", "roasted", "fried", "smoked", "drained", "leftover", "pickled", "dehydrated", "sweetened", "candied"]),
              !isCanned, unit != .piece("bottle"), let entry = IngredientFoods.exact(food), let match = entry.food else { return nil }
        let isSure = !entry.isUsualKind && !isLoose
        return KnownIngredient(name: Self.title(entry.names[0]), fdcId: match.fdcId, per100g: match.per100g, confidence: isSure ? .good : .check)
    }

    private static func title(_ name: String) -> String { name.prefix(1).uppercased() + name.dropFirst() }

    /// What to type in the food search. Nil when the line names no food.
    public var query: String? {
        guard !food.isEmpty, !isWater else { return nil }
        if let search = entry?.search { return search }
        let words = IngredientName.words(food)
        let bare = IngredientName.key(food, keepingAll: false).split(separator: " ")
        // The words as written, without the ones that only describe.
        let kept = words.filter { bare.contains(Substring(IngredientName.singular($0))) || $0.contains("-") }
        let query = (kept.isEmpty ? words : kept).prefix(8).joined(separator: " ") + (isCanned && !words.contains("canned") ? " canned" : "")
        return query.count < 2 ? nil : String(query.prefix(100))
    }

    /// The best of the search results, or nil when none is this food.
    public func bestMatch(in candidates: [IngredientCandidate]) -> (index: Int, confidence: MatchConfidence)? {
        func forms(_ text: String) -> Set<String> { Set(IngredientName.key(text, keepingAll: true).split(separator: " ").map(String.init)) }
        let wanted = forms(query ?? "").subtracting(["and", "or", "in", "with", "the"])
        guard !wanted.isEmpty, let noun = IngredientName.key(food).split(separator: " ").last.map(String.init) else { return nil }
        let hasOwnSearch = entry?.search != nil
        var best: (index: Int, score: Double, confidence: MatchConfidence)?
        for (index, candidate) in candidates.enumerated() {
            let words = forms(candidate.name)
            let share = Double(wanted.intersection(words).count) / Double(wanted.count)
            guard share >= 0.5, hasOwnSearch || words.contains(noun) else { continue }
            // "Chicken, breast, fried" is not what "chicken breast" means.
            let changes = Self.changing.intersection(words).subtracting(wanted).count
            let extra = words.subtracting(wanted).count
            var score = share - 0.35 * Double(changes) - 0.02 * Double(min(extra, 10)) - (candidate.isBranded ? 0.25 : 0)
            if words.contains("raw") { score += 0.1 }
            guard score > 0.1, score > best?.score ?? 0 else { continue }
            let confidence: MatchConfidence
            if share > 0.99, changes == 0, !candidate.isBranded { confidence = .good } else { confidence = share > 0.7 && changes == 0 ? .check : .unsure }
            best = (index, score, confidence)
        }
        return best.map { ($0.index, isLoose ? min($0.confidence, .check) : $0.confidence) }
    }

    private static let changing: Set<String> = [
        "cooked", "boiled", "steamed", "fried", "roasted", "baked", "braised", "grilled", "broiled", "toasted", "canned", "dried", "dehydrated",
        "powder", "juice", "sauce", "soup", "babyfood", "candied", "sweetened", "pickled", "breaded", "substitute", "imitation", "fast", "restaurant",
        "snack", "cake", "pie", "cookie", "bread", "candy", "oil", "salad", "sandwich", "pizza", "dressing", "flavored", "chip", "cracker",
        "cereal", "muffin", "stuffed", "smoked", "salted", "beverage", "drink", "dish", "meatless", "syrup", "paste", "mix", "flour", "dessert",
    ]
}
