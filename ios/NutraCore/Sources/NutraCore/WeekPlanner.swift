import Foundation

/// Fills the empty meals of a week with the app's recipes: no AI and no network, and the same seed gives the same week.
/// A recipe that doesn't fit is never used. When too few fit, they repeat or a meal stays empty, and `notes` says so.
public struct WeekPlanner: Sendable {
    /// What is already known about one day.
    public struct Day: Equatable, Sendable {
        /// 0 is the first day of the week.
        public var index: Int
        /// Everything planned or eaten that has nutrition.
        public var known: Nutrients
        /// Meals that `known` covers.
        public var covered: Set<Meal>
        /// Meals to fill, in order.
        public var open: [Meal]
        /// This day's calorie goal, when it differs from the daily target.
        public var goalKcal: Double?

        public init(index: Int, known: Nutrients = .zero, covered: Set<Meal> = [], open: [Meal] = Meal.allCases) {
            self.index = index
            self.known = known
            self.covered = covered
            self.open = open
        }

        /// `diary` is what was eaten, for today only. Foods marked as eaten are in there, so they aren't counted twice.
        public init(index: Int, foods: [PlannedFood], wanted: Set<Meal>, diary: (total: Nutrients, meals: Set<Meal>)? = nil,
                    ahead: [Meal] = Meal.allCases) {
            let today = foods.filter { $0.day == index }
            let counted = diary == nil ? today : today.filter { !$0.eaten }
            let unknown = Set(counted.filter { $0.nutrition == nil }.map(\.meal))
            let taken = Set(today.map(\.meal)).union(diary?.meals ?? [])
            self.init(index: index, known: counted.compactMap(\.nutrition).sum() + (diary?.total ?? .zero),
                      covered: taken.subtracting(unknown),
                      open: Meal.allCases.filter { wanted.contains($0) && ahead.contains($0) && !taken.contains($0) })
        }

        /// The share of the day to leave for main meals nobody knows the nutrition of, or that aren't being planned.
        var reserved: Double {
            WeekPlanner.mainShares.filter { !covered.contains($0.key) && !open.contains($0.key) }.map(\.value).reduce(0, +)
        }
    }

    public struct Pick: Equatable, Sendable {
        public let day: Int
        public let meal: Meal
        public let recipe: HomeRecipe
        public let servings: Double
    }

    public struct Gap: Equatable, Sendable {
        public let day: Int
        public let meal: Meal
    }

    public struct Result: Equatable, Sendable {
        public let picks: [Pick]
        /// Meals nothing was found for.
        public let gaps: [Gap]
        /// Days that come to clearly less than the calorie target.
        public let lightDays: [Int]
        /// What the person should know about this plan, in plain words.
        public let notes: [String]
    }

    private static let mainShares: [Meal: Double] = [.breakfast: 0.27, .lunch: 0.33, .dinner: 0.4]

    public let plan: IntakePlan
    /// Recipes that fit everything chosen, at one serving.
    public let recipes: [HomeRecipe]
    private let options: [Option]

    public init(plan: IntakePlan, styles: Set<RecipeStyle> = [], avoid: FoodsToAvoid = FoodsToAvoid()) {
        self.plan = plan
        let chosen = RecipeLibrary.recipes(forAll: plan.conditions).filter { recipe in
            styles.allSatisfy { $0.includes(recipe) } && avoid.found(in: recipe).isEmpty && recipe.suits(plan, portion: 1)
        }
        recipes = chosen
        options = chosen.flatMap { recipe in
            (recipe.meal == .snack ? [1] : [1, 1.5, 2]).filter { $0 == 1 || recipe.suits(plan, portion: $0) }
                .map { Option(recipe: recipe, portion: $0, plan: plan) }
        }
    }

    /// Lunch and dinner can trade places; nobody wants chili for breakfast.
    public func recipes(for meal: Meal) -> [HomeRecipe] { recipes.filter { Self.goes($0.meal, as: meal) } }

    private static func goes(_ recipe: Meal, as meal: Meal) -> Bool {
        recipe == meal || ([.lunch, .dinner].contains(recipe) && [.lunch, .dinner].contains(meal))
    }

    /// `planned` is the whole week as it is, so that what is already there isn't repeated and its leftovers get used.
    public func fill(_ days: [Day], planned: [PlannedFood] = [], seed: UInt64) -> Result {
        var random = SplitMix64(state: seed)
        var all = planned
        var picks: [Pick] = []
        var gaps: [Gap] = []
        var light: [Int] = []
        for day in days.sorted(by: { $0.index < $1.index }) where !day.open.isEmpty {
            let found = fill(day, week: all, random: &random)
            for (meal, option) in zip(day.open, found) {
                guard let option else {
                    gaps.append(Gap(day: day.index, meal: meal))
                    continue
                }
                picks.append(Pick(day: day.index, meal: meal, recipe: option.recipe, servings: option.portion))
                all.append(PlannedFood(recipe: option.recipe, day: day.index, meal: meal, servings: option.portion))
            }
            let total = found.compactMap { $0?.kcal }.reduce(day.known.kcal, +)
            if total < goalKcal(day) * (1 - day.reserved) * 0.85 { light.append(day.index) }
        }
        return Result(picks: picks, gaps: gaps, lightDays: light,
                      notes: notes(days, picks: picks, gaps: gaps, light: light, week: all))
    }

    /// Never aims lower than the least the app suggests, whatever was typed as a target.
    private func goalKcal(_ day: Day) -> Double { max(day.goalKcal ?? plan.targets.kcal, plan.minimumKcal) }

    // MARK: One day

    private struct Option: Sendable {
        let recipe: HomeRecipe
        let portion: Double
        let kcal: Double
        let limited: SIMD8<Double>

        init(recipe: HomeRecipe, portion: Double, plan: IntakePlan) {
            self.recipe = recipe
            self.portion = portion
            let total = recipe.perServing.scaled(by: portion)
            kcal = total.kcal
            limited = WeekPlanner.limited(total)
        }
    }

    private struct Scored {
        let option: Option
        let cost: Double
    }

    private static let limitable: [TrendNutrient] = [.sodium, .satFat, .potassium, .phosphorus, .protein]

    private static func limited(_ total: Nutrients) -> SIMD8<Double> {
        var out = SIMD8<Double>.zero
        for (i, nutrient) in limitable.enumerated() { out[i] = nutrient.value(in: total) ?? 0 }
        return out
    }

    /// What is left of each limit; infinite for what isn't limited for this person.
    private func room(on day: Day) -> SIMD8<Double> {
        let used = Self.limited(day.known)
        var out = SIMD8<Double>(repeating: .infinity)
        for (i, nutrient) in Self.limitable.enumerated() where plan.aim(nutrient) == .limit {
            if let limit = plan.target(nutrient) { out[i] = limit * (1 - day.reserved) - used[i] }
        }
        return out
    }

    /// One option, or nil, for each of the day's open meals.
    private func fill(_ day: Day, week: [PlannedFood], random: inout SplitMix64) -> [Option?] {
        // One draw per recipe whatever happens next, so the result depends on nothing but the input.
        let luck = Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, random.next01() * 0.4) })
        let batches = CookedBatch.all(in: week)
        let scored = day.open.map { meal in
            options.filter { Self.goes($0.recipe.meal, as: meal) }
                .map { Scored(option: $0, cost: cost($0, meal: meal, day: day.index, week: week, batches: batches)
                    + (luck[$0.recipe.id] ?? 0)) }
                .sorted { ($0.cost, $0.option.recipe.id, $0.option.portion) < ($1.cost, $1.option.recipe.id, $1.option.portion) }
        }
        let room = room(on: day)
        let goal = goalKcal(day)
        let aim = goal * (1 - day.reserved) - day.known.kcal
        // The best few recipes per meal are enough on most days. When they leave a gap, look at every recipe: if
        // a full day within the limits exists at all, it also exists with single servings.
        let shares = day.open.map { Self.mainShares[$0] ?? 0.1 }
        let short = zip(scored, shares).map { shortlist($0, kcal: aim * $1 / shares.reduce(0, +), goal: goal) }
        var search = DaySearch(options: short, aim: aim, goal: goal, room: room)
        search.run()
        if search.best.contains(where: { $0 == nil }) {
            var wide = DaySearch(options: scored.map { $0.filter { $0.option.portion == 1 } }, aim: aim, goal: goal, room: room)
            wide.run()
            if wide.bestCost < search.bestCost { search = wide }
        }
        return search.best.map { $0?.option }
    }

    /// Recipes worth trying for a meal of about `kcal`.
    private func shortlist(_ scored: [Scored], kcal: Double, goal: Double) -> [Scored] {
        func misfit(_ item: Scored) -> Double { item.cost + abs(item.option.kcal - kcal) / goal * 6 }
        var ids: [String] = []
        for item in scored.map({ ($0, misfit($0)) }).sorted(by: { $0.1 < $1.1 }).map(\.0) where !ids.contains(item.option.recipe.id) {
            ids.append(item.option.recipe.id)
            if ids.count == 7 { break }
        }
        return scored.filter { ids.contains($0.option.recipe.id) }
    }

    /// How much better it would be to eat something else. Cooking once for two meals is good; a third time is dull.
    private func cost(_ option: Option, meal: Meal, day: Int, week: [PlannedFood], batches: [CookedBatch]) -> Double {
        let times = Double(week.filter { $0.recipeId == option.recipe.id }.count)
        let swapped = option.recipe.meal == meal ? 0 : 0.3
        let isLeftover = batches.contains {
            $0.recipeId == option.recipe.id && $0.left >= option.portion - 0.001
                && (1...CookedBatch.keepsDays).contains(day - $0.day)
        }
        if isLeftover { return times <= 1 ? 0 : 0.6 * times }
        return 0.3 + swapped + 0.7 * times
    }

    private struct DaySearch {
        let options: [[Scored]]
        let aim: Double
        let goal: Double
        let room: SIMD8<Double>
        var best: [Scored?] = []
        var bestCost = Double.infinity
        private var chosen: [Scored?] = []

        /// Far more than any repeat, so a meal is only left empty when nothing fits.
        private static let empty = 20.0
        private static let twiceADay = 4.0

        init(options: [[Scored]], aim: Double, goal: Double, room: SIMD8<Double>) {
            self.options = options
            self.aim = aim
            self.goal = goal
            self.room = room
        }

        /// Eating enough matters more than variety: past a tenth off the target the cost climbs fast.
        private func offTarget(_ kcal: Double) -> Double {
            let share = abs(kcal - aim) / goal
            return share * 8 + max(share - 0.1, 0) * 25
        }

        mutating func run() { step(cost: 0, kcal: 0, used: .zero) }

        private mutating func step(cost: Double, kcal: Double, used: SIMD8<Double>) {
            // More food only adds to what is over, so this is the least any day from here on can cost.
            let over = kcal > aim ? offTarget(kcal) : 0
            guard cost + over < bestCost else { return }
            guard chosen.count < options.count else {
                let total = cost + offTarget(kcal)
                if total < bestCost {
                    best = chosen
                    bestCost = total
                }
                return
            }
            for item in options[chosen.count] {
                let total = used + item.option.limited
                // A hair of slack for rounding.
                guard all(total .<= room + 0.001) else { continue }
                let twice = chosen.contains { $0?.option.recipe.id == item.option.recipe.id }
                chosen.append(item)
                step(cost: cost + item.cost + (twice ? Self.twiceADay : 0), kcal: kcal + item.option.kcal, used: total)
                chosen.removeLast()
            }
            chosen.append(nil)
            step(cost: cost + Self.empty, kcal: kcal, used: used)
            chosen.removeLast()
        }
    }

    // MARK: What to tell the person

    private func notes(_ days: [Day], picks: [Pick], gaps: [Gap], light: [Int], week: [PlannedFood]) -> [String] {
        var out: [String] = []
        let wanted = Meal.allCases.filter { meal in days.contains { $0.open.contains(meal) } }
        let none = wanted.filter { recipes(for: $0).isEmpty }
        if !none.isEmpty {
            let names = none.map(\.planName).joined(separator: " or ")
            out.append("None of our recipes for \(names) fit everything you chose, so those meals are left empty. A dietitian can help you find some.")
        }
        let blocked = gaps.filter { !none.contains($0.meal) }.count
        if blocked > 0 {
            out.append("\(blocked == 1 ? "1 meal is" : "\(blocked) meals are") left empty, because every recipe that suits you would go over one of that day's limits.")
        }
        let cooked = Dictionary(grouping: CookedBatch.all(in: week), by: \.recipeId)
        let repeats = Set(picks.map(\.recipe.id)).contains { id in
            (cooked[id]?.count ?? 0) > 1 || week.filter { $0.recipeId == id }.count > 2
        }
        if repeats {
            out.append("Only \(recipes.count == 1 ? "1 recipe fits" : "\(recipes.count) recipes fit") everything you chose, so some come back during the week.")
        }
        if !light.isEmpty {
            out.append("\(light.count == 1 ? "1 day comes" : "\(light.count) days come") to less than your calorie target. This plan isn't all you should eat on \(light.count == 1 ? "that day" : "those days"): add more food that suits you.")
        }
        if !picks.isEmpty, ConditionCatalog.normalized(plan.conditions).contains("ckd") {
            out.append("Portions of protein are small, for kidney disease without dialysis. On dialysis most people need more: ask your dietitian before you follow this plan.")
        }
        if days.contains(where: { $0.reserved > 0 && !$0.open.isEmpty }) {
            out.append("Some meals aren't counted, so room was left for them.")
        }
        return out
    }
}

extension HomeRecipe {
    /// Whether this much of it suits someone. The labels are for one serving, and a bigger one can be too much
    /// potassium, carbs or FODMAPs.
    func suits(_ plan: IntakePlan, portion: Double) -> Bool {
        let ids = ConditionCatalog.normalized(plan.conditions)
        guard conditions.isSuperset(of: ids) else { return false }
        let total = perServing.scaled(by: portion)
        if ids.contains("ckd") {
            let limits = KidneyServing.limits(meal)
            guard total.sodiumMg <= limits.sodiumMg, total.potassiumMg ?? .infinity <= limits.potassiumMg,
                  total.phosphorusMg ?? .infinity <= limits.phosphorusMg else { return false }
        }
        if ids.contains("ibs") {
            let low = ingredients.allSatisfy { $0.grams / Double(servings) * portion <= $0.food.fodmapMaxG ?? .infinity }
            guard low else { return false }
        }
        let level = HealthVerdict.evaluate(name: title, item: total, targets: plan.targets, dailyGoalKcal: plan.targets.kcal,
                                           consumed: .zero, conditionIds: ids, mineralLimits: plan.mineralLimits).level
        return portion > 1 ? level == .goodFit : level != .notRecommended
    }
}

extension Meal {
    /// In a sentence: "a snack" rather than "Snacks".
    public var planName: String { rawValue }
}

extension MealSlot {
    /// The meals of today still to come.
    public static func ahead(at date: Date, calendar: Calendar = .current) -> [Meal] {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        switch (c.hour ?? 0) * 60 + (c.minute ?? 0) {
        case ..<(11 * 60): return Meal.allCases
        case ..<(15 * 60): return [.lunch, .dinner, .snack]
        case ..<(21 * 60 + 30): return [.dinner, .snack]
        default: return []
        }
    }
}

/// A small, well-known generator: Swift's own can't be seeded.
struct SplitMix64 {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0 ..< 1
    mutating func next01() -> Double { Double(next() >> 11) / 9_007_199_254_740_992 }
}
