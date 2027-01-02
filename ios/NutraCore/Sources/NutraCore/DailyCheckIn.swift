import Foundation

/// One useful sentence about today, worked out on the phone from what was logged. It may point to a limit or to what
/// is still missing, and never asks anyone to eat less.
public struct DailyCheckIn: Equatable, Sendable {
  public struct Food: Sendable {
    public var meal: Meal
    public var nutrients: Nutrients
    public init(meal: Meal, nutrients: Nutrients) {
      self.meal = meal
      self.nutrients = nutrients
    }
  }

  public struct Input: Sendable {
    /// Today's.
    public var foods: [Food]
    public var plan: IntakePlan
    /// Today's calorie goal.
    public var goalKcal: Double
    public var mealSplit: MealSplit?
    /// Logged days of the last seven, without today.
    public var week: [LoggedDay]
    public var now: Date
    public var calendar: Calendar

    public init(foods: [Food], plan: IntakePlan, goalKcal: Double, mealSplit: MealSplit? = nil, week: [LoggedDay],
                now: Date, calendar: Calendar = .current) {
      self.foods = foods
      self.plan = plan
      self.goalKcal = goalKcal
      self.mealSplit = mealSplit
      self.week = week
      self.now = now
      self.calendar = calendar
    }
  }

  public enum Topic: Equatable, Sendable { case lowIntake, overLimit, nearLimit, moreFood, carbs, addMore, start, week, onTrack }

  public let topic: Topic
  public let text: String
  /// Why the numbers may be too low.
  public var note: String?
  public var nutrient: TrendNutrient?
  /// The meal `recipes` are for.
  public var meal: Meal?
  public var recipes: [HomeRecipe] = []

  init(_ topic: Topic, _ text: String, nutrient: TrendNutrient? = nil) {
    self.topic = topic
    self.text = text
    self.nutrient = nutrient
  }

  public init(_ input: Input) {
    let day = Day(input)
    var found = day.lowIntake() ?? day.overLimit() ?? day.nearLimit() ?? day.moreFood() ?? day.carbs() ?? day.addMore()
      ?? day.start() ?? day.week() ?? day.onTrack
    if let nutrient = found.nutrient, found.topic != .week, found.topic != .start { found.note = day.unlistedNote(nutrient) }
    self = found
  }
}

/// The day so far and what could be said about it. Each check gives nil when it has nothing to say.
private struct Day {
  let input: DailyCheckIn.Input
  let total: Nutrients
  /// Breakfast, lunch and dinner that are still to come and have nothing logged.
  let upcoming: [Meal]

  private var plan: IntakePlan { input.plan }
  private var next: Meal? { upcoming.first }
  private var hour: Int { input.calendar.component(.hour, from: input.now) }

  /// Protein is a limit with kidney disease too, but too little of it does harm as well, so it is left to the diary.
  private var limits: [(nutrient: TrendNutrient, limit: Double)] {
    [TrendNutrient.sodium, .satFat, .potassium, .phosphorus].compactMap { nutrient in
      guard plan.aim(nutrient) == .limit, let limit = plan.target(nutrient) else { return nil }
      return (nutrient, limit)
    }
  }

  init(_ input: DailyCheckIn.Input) {
    self.input = input
    total = input.foods.map(\.nutrients).sum()
    let parts = input.calendar.dateComponents([.hour, .minute], from: input.now)
    let minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    let logged = Set(input.foods.filter { $0.nutrients.kcal > 0 }.map(\.meal))
    // The same hours as `MealSlot`.
    upcoming = [(Meal.breakfast, 11 * 60), (.lunch, 15 * 60), (.dinner, 21 * 60 + 30)]
      .filter { minutes < $0.1 && !logged.contains($0.0) }.map(\.0)
  }

  private func eaten(_ nutrient: TrendNutrient) -> Double { nutrient.value(in: total) ?? 0 }
  private func name(_ nutrient: TrendNutrient) -> String { nutrient.title.lowercased() }

  /// "lunch", "lunch and dinner".
  private var upcomingNames: String {
    let names = upcoming.map { $0.title.lowercased() }
    return names.count < 2 ? names.first ?? "" : names.dropLast().joined(separator: ", ") + " and " + (names.last ?? "")
  }

  /// A budget is rounded down, so that keeping to it always keeps to the limit.
  private func about(_ value: Double, _ nutrient: TrendNutrient) -> Double {
    let step = nutrient.unit == "mg" ? 50.0 : value >= 20 ? 5 : 1
    return (value / step).rounded(.down) * step
  }

  // MARK: Checks, most important first

  func lowIntake() -> DailyCheckIn? {
    if plan.isLow(input.week) {
      return DailyCheckIn(.lowIntake, "The food logged this week adds up to less than most people need. "
        + "If that is all you ate, please talk to your doctor or dietitian.")
    }
    // The day's meals are over and hardly add up to one.
    if next == nil, hour >= 18, total.kcal > 0, total.kcal < plan.minimumKcal * 0.7 {
      return DailyCheckIn(.lowIntake, "Today's food adds up to less than most people need. "
        + "Add anything that's missing, and have something more if you're hungry.")
    }
    return nil
  }

  func overLimit() -> DailyCheckIn? {
    let over = limits.filter { eaten($0.nutrient) > $0.limit }
      .max { eaten($0.nutrient) / $0.limit < eaten($1.nutrient) / $1.limit }
    guard let (nutrient, limit) = over else { return nil }
    let numbers = "\(nutrient.format(eaten(nutrient))) of \(nutrient.format(limit))"
    guard let next else {
      return DailyCheckIn(.overLimit, "Today went past your \(name(nutrient)) limit (\(numbers)). Tomorrow is a new day.", nutrient: nutrient)
    }
    return suggesting(DailyCheckIn(.overLimit, "You're past today's \(name(nutrient)) limit (\(numbers)), so for \(next.title.lowercased()) "
                                     + "pick something you enjoy that is low in it.", nutrient: nutrient)) {
      (nutrient.value(in: $0) ?? .infinity) <= limit * 0.1
    }
  }

  func nearLimit() -> DailyCheckIn? {
    guard let next, total.kcal > 0 else { return nil }
    let meals = Double(upcoming.count)
    let left = limits.map { (nutrient: $0.nutrient, limit: $0.limit, each: ($0.limit - eaten($0.nutrient)) / meals) }
    // A third of the day each would be the easy case; say something when it is clearly less than that.
    guard let (nutrient, limit, each) = left.min(by: { $0.each / $0.limit < $1.each / $1.limit }), each < limit / 4 else { return nil }
    let budget = about(each, nutrient)
    let text: String
    if budget < limit * 0.06 {
      text = "You're close to today's \(name(nutrient)) limit (\(nutrient.format(eaten(nutrient))) of \(nutrient.format(limit))), "
        + "so for \(next.title.lowercased()) pick something you enjoy that is low in it."
    } else {
      text = "Keep \(upcomingNames) to about \(nutrient.format(budget)) of \(name(nutrient))\(upcoming.count > 1 ? " each" : "") "
        + "to stay within today's limit of \(nutrient.format(limit))."
    }
    return suggesting(DailyCheckIn(.nearLimit, text, nutrient: nutrient)) { (nutrient.value(in: $0) ?? .infinity) <= max(budget, limit * 0.06) }
  }

  func moreFood() -> DailyCheckIn? {
    guard upcoming == [.dinner], hour >= 15, total.kcal > 0, input.goalKcal > 0, total.kcal < input.goalKcal * 0.45 else { return nil }
    let left = ((input.goalKcal - total.kcal) / 50).rounded(.down) * 50
    return suggesting(DailyCheckIn(.moreFood, "Going by what's logged, there is plenty of room for a full dinner: about "
                                     + "\(TrendNutrient.calories.format(left)) are left in today's goal.", nutrient: .calories)) { $0.kcal >= 400 }
  }

  /// With diabetes, what the plan has for the next meal. Only information: how carbs and insulin go together is for
  /// the care team, so nothing is said once the day's carbs are used up.
  func carbs() -> DailyCheckIn? {
    guard !Set(plan.conditions).isDisjoint(with: ["t1_diabetes", "t2_diabetes"]), let next, let goal = plan.target(.carbs) else { return nil }
    let text: String
    let grams: Double
    if let split = input.mealSplit {
      grams = split.goal(for: next, dayKcal: input.goalKcal, dayCarbsG: goal).carbsG
      text = "Your plan has about \(TrendNutrient.carbs.format(grams)) of carbs for \(next.title.lowercased())."
    } else {
      let left = goal - total.carbsG
      grams = left / Double(upcoming.count)
      let spread = upcoming.count > 1 ? ", or \(TrendNutrient.carbs.format(about(grams, .carbs))) each for \(upcomingNames)"
        : " for \(next.title.lowercased())"
      text = "Today's goal has about \(TrendNutrient.carbs.format(about(left, .carbs))) of carbs left\(spread)."
    }
    guard grams >= 15 else { return nil }
    return suggesting(DailyCheckIn(.carbs, text, nutrient: .carbs)) { (grams * 0.4...grams).contains($0.carbsG) }
  }

  func addMore() -> DailyCheckIn? {
    guard upcoming == [.dinner], total.kcal > 0 else { return nil }
    // More fiber can hurt during an IBD flare or with IBS.
    let fiber = Set(plan.conditions).isDisjoint(with: ["ibs", "ibd"]) ? [TrendNutrient.fiber] : []
    for nutrient in fiber + [.protein] where plan.aim(nutrient) == .atLeast {
      guard let target = plan.target(nutrient) else { continue }
      let gap = target - eaten(nutrient)
      // As much as one dinner can hold.
      guard gap >= 4, gap <= (nutrient == .fiber ? 15 : 45) else { continue }
      return suggesting(DailyCheckIn(.addMore, "A dinner with about \(nutrient.format(gap.rounded(.up))) of \(name(nutrient)) would bring you to "
                                       + "today's \(nutrient.format(target)).", nutrient: nutrient)) { (nutrient.value(in: $0) ?? 0) >= gap * 0.6 }
    }
    return nil
  }

  func start() -> DailyCheckIn? {
    guard total.kcal <= 0 else { return nil }
    guard let next else { return DailyCheckIn(.start, "Nothing is logged for today. You can still add what you ate.") }
    let days = input.week.count
    let hardest = limits.map { item in
      (nutrient: item.nutrient, over: input.week.filter { (item.nutrient.value(in: $0.total) ?? 0) > item.limit }.count)
    }.max { $0.over < $1.over }
    if days >= WeeklyReport.enoughDays, let hardest, hardest.over * 2 >= days {
      let limit = plan.target(hardest.nutrient) ?? 0
      return suggesting(DailyCheckIn(.start, "\(hardest.nutrient.title) went over your limit on \(hardest.over) of the last \(days) logged days, "
                                       + "so \(next.title.lowercased()) is a good place to start low.", nutrient: hardest.nutrient)) {
        (hardest.nutrient.value(in: $0) ?? .infinity) <= limit / 4
      }
    }
    return suggesting(DailyCheckIn(.start, "Nothing is logged yet today. Here is an idea or two for \(next.title.lowercased()).")) { _ in true }
      .orPlain("Nothing is logged yet today. Add your next meal whenever you're ready.")
  }

  /// Only days with enough food count: a limit is easy to keep on a day without meals, and that is nothing to praise.
  func week() -> DailyCheckIn? {
    let fed = input.week.filter { $0.total.kcal >= plan.minimumKcal }
    guard fed.count >= WeeklyReport.enoughDays else { return nil }
    let kept = limits.filter { limit in limit.nutrient.mineral.map { mineral in fed.allSatisfy { $0.unlisted[mineral] == 0 } } ?? true }
      .map { item in (nutrient: item.nutrient, days: fed.filter { (item.nutrient.value(in: $0.total) ?? 0) <= item.limit }.count) }
      .max { $0.days < $1.days }
    guard let kept, Double(kept.days) >= Double(fed.count) * 0.7 else { return nil }
    return DailyCheckIn(.week, "\(kept.nutrient.title) stayed within your limit on \(kept.days) of the last \(fed.count) logged days.",
                        nutrient: kept.nutrient)
  }

  var onTrack: DailyCheckIn {
    guard let (nutrient, limit) = limits.max(by: { eaten($0.nutrient) / $0.limit < eaten($1.nutrient) / $1.limit }) else {
      return DailyCheckIn(.onTrack, "You've logged \(TrendNutrient.calories.format(total.kcal)) so far today.")
    }
    return DailyCheckIn(.onTrack, "Going by what's logged, today is within your limits. The closest is \(name(nutrient)), at "
                          + "\(nutrient.format(eaten(nutrient))) of \(nutrient.format(limit)).", nutrient: nutrient)
  }

  func unlistedNote(_ nutrient: TrendNutrient) -> String? {
    let count = input.foods.filter { nutrient.looksMissing(in: $0.nutrients) }.count
    guard count > 0 else { return nil }
    return (count == 1 ? "1 food today doesn't" : "\(count) foods today don't") + " list \(name(nutrient)), so the real amount is higher."
  }

  // MARK: Recipes

  /// Adds up to two recipes for the next meal that suit every condition and `fits`. None is better than a poor one.
  private func suggesting(_ checkIn: DailyCheckIn, where fits: (Nutrients) -> Bool) -> DailyCheckIn {
    guard let next else { return checkIn }
    let good = RecipeLibrary.recipes(forAll: plan.conditions).filter { recipe in
      guard recipe.meal == next, fits(recipe.perServing) else { return false }
      let plain = HealthVerdict.evaluate(name: recipe.title, item: recipe.perServing, targets: plan.targets, dailyGoalKcal: input.goalKcal,
                                         consumed: total, conditionIds: plan.conditions, mineralLimits: plan.mineralLimits)
      // The label beside the recipe must not argue with this card.
      return recipe.verdict(plain, conditionIds: plan.conditions).level != .notRecommended
    }
    guard !good.isEmpty else { return checkIn }
    let today = input.calendar.ordinality(of: .day, in: .era, for: input.now) ?? 0
    var out = checkIn
    out.meal = next
    out.recipes = (0..<min(2, good.count)).map { good[(today + $0) % good.count] }
    return out
  }
}

private extension DailyCheckIn {
  /// This one, or a plain sentence when no recipe was found to go with it.
  func orPlain(_ text: String) -> DailyCheckIn { recipes.isEmpty ? DailyCheckIn(topic, text) : self }
}
