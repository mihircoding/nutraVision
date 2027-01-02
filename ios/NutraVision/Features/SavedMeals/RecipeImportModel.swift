import Foundation
import NutraCore
import Observation

/// An imported recipe while its ingredients are matched to foods and checked. Nothing is saved before the person says so.
@Observable
@MainActor
final class RecipeImportModel {
    struct Line: Identifiable {
        enum Status: Equatable { case counted, looking, water, skipped, noFood, noAmount }

        let id = UUID()
        let parsed: IngredientLine
        /// Per serving of the food; how many of those is worked out from `grams`.
        var food: SavedFood?
        var grams: Double?
        /// The amount of a food whose serving has no weight.
        var servings: Double?
        var foodConfidence = MatchConfidence.unsure
        var amountConfidence = MatchConfidence.unsure
        /// Other foods the search found.
        var results: [FoodItem] = []
        var isSkipped = false
        var isLooking = false
        /// The person chose the food or typed the amount.
        var isChecked = false

        init(_ text: String) {
            parsed = IngredientLine(text)
            if let weight = parsed.weight {
                grams = weight.grams
                amountConfidence = weight.confidence
            }
            if let known = parsed.known {
                food = SavedFood(name: known.name, servingDesc: "100 g", servingGrams: 100, perServing: known.per100g,
                                 source: .search, sourceRef: String(known.fdcId))
                foodConfidence = known.confidence
            }
        }

        /// What one serving of the food weighs; nil when nobody knows.
        var each: Double? { food?.servingGrams.flatMap { $0 > 0 ? $0 : nil } }
        var confidence: MatchConfidence { min(foodConfidence, each == nil ? .good : amountConfidence) }

        var status: Status {
            if isSkipped { return .skipped }
            if parsed.isWater, food == nil { return .water }
            if isLooking { return .looking }
            if food == nil { return .noFood }
            return counted == nil ? .noAmount : .counted
        }

        /// As it goes in the recipe; nil when it can't be counted.
        var counted: SavedFood? {
            guard !isSkipped, var food else { return nil }
            if let each {
                guard let grams, grams > 0 else { return nil }
                let rounded = grams < 10 ? (grams * 10).rounded() / 10 : grams.rounded()
                let amount = max(rounded, 0.1)
                food.perServing = food.perServing.scaled(by: amount / each)
                food.servingDesc = "\(amount.formatted(.number.precision(.fractionLength(0...1)).grouping(.never))) \(unit)"
                food.servingGrams = amount
                food.servings = 1
            } else {
                guard let servings, servings > 0 else { return nil }
                food.servings = servings
            }
            return food
        }

        /// "ml" for a drink that lists its serving in those.
        var unit: String { food.map { AmountUnit.of(servingDesc: $0.servingDesc) } ?? "g" }
    }

    let source: URL?
    /// The page or text didn't say.
    let servingsUnknown: Bool
    /// Ingredients beyond the most a recipe can have.
    let leftOut: Int
    var name: String
    var servings: Int
    private(set) var lines: [Line]
    private(set) var searchError: String?
    private(set) var isSearching = false

    private var task: Task<Void, Never>?
    private var queue: [String] = []
    /// The same ingredients come back in most recipes, and everyone shares one hourly number of searches.
    private static var found: [String: [FoodItem]] = [:]

    init(_ recipe: ImportedRecipe, source: URL?) {
        self.source = source
        name = recipe.name ?? ""
        servings = recipe.servings ?? 1
        servingsUnknown = recipe.servings == nil
        leftOut = recipe.leftOut
        lines = recipe.lines.map(Line.init)
    }

    // MARK: Totals

    var counted: [SavedFood] { lines.compactMap(\.counted) }
    /// Every line that the nutrition leaves out, in the recipe's own words. Water has none to leave out.
    var notCounted: [String] { lines.filter { ![.counted, .water].contains($0.status) }.map(\.parsed.text) }
    var hidesMinerals: Bool { IngredientLine.hidesMinerals(notCounted) }
    var perServing: Nutrients {
        let sum = counted.map(\.total).completeSum().scaled(by: 1 / Double(max(servings, 1)))
        return hidesMinerals ? sum.withoutMinerals : sum
    }

    func row(userId: UUID) -> SavedMealRow {
        let left = notCounted
        return SavedMealRow(userId: userId, kind: .recipe, name: String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(SavedMealRow.maxName)),
                            servings: Double(servings), items: counted, sourceUrl: source?.absoluteString, notCounted: left.isEmpty ? nil : left)
    }

    // MARK: Changes

    func line(_ id: UUID) -> Line? { lines.first { $0.id == id } }

    private func change(_ id: UUID, _ change: (inout Line) -> Void) {
        guard let i = lines.firstIndex(where: { $0.id == id }) else { return }
        change(&lines[i])
    }

    func setSkipped(_ id: UUID, _ skipped: Bool) { change(id) { $0.isSkipped = skipped } }

    func setGrams(_ id: UUID, _ grams: Double?) {
        change(id) { line in
            line.grams = grams
            line.amountConfidence = .good
            line.isChecked = true
        }
    }

    func setServings(_ id: UUID, _ servings: Double) {
        change(id) { line in
            line.servings = servings
            line.isChecked = true
        }
    }

    /// The recipe's own amount stays, unless another one was chosen along with the food.
    func choose(_ food: SavedFood, for id: UUID) {
        change(id) { line in
            line.food = food
            line.foodConfidence = .good
            line.isSkipped = false
            line.isLooking = false
            line.isChecked = true
            if let each = line.each {
                if food.servings != 1 {
                    line.grams = food.servings * each
                    line.amountConfidence = .good
                }
            } else {
                line.servings = food.servings
            }
        }
    }

    // MARK: Looking up foods

    /// Looks up the lines that have no food yet, two at a time and each ingredient once.
    func lookUp() {
        guard !isSearching else { return }
        searchError = nil
        var seen = Set<String>()
        queue = []
        for i in lines.indices where lines[i].food == nil && !lines[i].isSkipped {
            guard let query = lines[i].parsed.query else { continue }
            if let known = Self.found[query] {
                apply(known, for: query)
            } else {
                lines[i].isLooking = true
                if seen.insert(query).inserted { queue.append(query) }
            }
        }
        guard !queue.isEmpty else { return }
        isSearching = true
        task = Task {
            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<2 { group.addTask { await self.work() } }
            }
            isSearching = false
            for i in lines.indices { lines[i].isLooking = false }
        }
    }

    func stop() { task?.cancel() }

    private func work() async {
        while !Task.isCancelled, !queue.isEmpty {
            let query = queue.removeFirst()
            do {
                let items = try await Backend.shared.searchFoods(query: query)
                if Self.found.count > 300 { Self.found = [:] }
                Self.found[query] = items
                apply(items, for: query)
            } catch {
                queue = []  // over the limit or offline: more tries would only fail too
                if !Task.isCancelled { searchError = error.localizedDescription }
            }
        }
    }

    private func apply(_ items: [FoodItem], for query: String) {
        // Without a weight or calories a food can't be counted, and an unlisted 0 must not pass for none.
        let usable = items.filter { ($0.servingGrams ?? 0) > 0 && $0.missing?.contains("calories") != true }
        let candidates = usable.map { IngredientCandidate(name: $0.name, isBranded: $0.brand != nil) }
        for i in lines.indices where lines[i].parsed.query == query {
            lines[i].isLooking = false
            lines[i].results = Array(usable.prefix(8))
            guard lines[i].food == nil, let best = lines[i].parsed.bestMatch(in: candidates) else { continue }
            lines[i].food = SavedFood(item: usable[best.index], servings: 1, source: .search)
            lines[i].foodConfidence = best.confidence
        }
    }
}
