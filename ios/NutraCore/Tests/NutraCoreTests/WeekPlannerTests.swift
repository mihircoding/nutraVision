import XCTest
@testable import NutraCore

final class WeekPlannerTests: XCTestCase {
    private func intake(_ ids: [String], kcal: Double? = nil, limits: MineralLimits = .none) -> IntakePlan {
        let stats = BodyStats(sex: .unspecified, birthDate: nil, heightCm: nil, weightKg: nil, activity: .light)
        var targets = TargetCalculator.targets(stats: stats, conditionIds: ids, weeklyRateKg: 0)
        if let kcal { targets.kcal = kcal }
        return IntakePlan(targets: targets, mineralLimits: limits, conditions: ids, sex: .unspecified)
    }

    private let week = (0..<7).map { WeekPlanner.Day(index: $0) }

    private func total(_ picks: [WeekPlanner.Pick], _ day: Int) -> Nutrients {
        picks.filter { $0.day == day }.map { $0.recipe.perServing.scaled(by: $0.servings) }.sum()
    }

    func testSameSeedSameWeek() {
        let planner = WeekPlanner(plan: intake(["general"]))
        let first = planner.fill(week, seed: 7)
        XCTAssertEqual(first, planner.fill(week.reversed(), seed: 7))
        XCTAssertEqual(first, WeekPlanner(plan: intake(["general"])).fill(week, seed: 7))
        XCTAssertNotEqual(first.picks, planner.fill(week, seed: 8).picks)
    }

    /// Every condition, every pair and a few harder mixes: nothing that doesn't fit, and no day over a limit.
    func testNeverUsesARecipeThatDoesNotFitAndStaysUnderTheLimits() {
        let ids = ConditionCatalog.all.map(\.id)
        var cases = ids.map { [$0] }
        for (i, a) in ids.enumerated() { for b in ids[(i + 1)...] where a != "general" && b != "general" { cases.append([a, b]) } }
        cases += [["ckd", "t2_diabetes", "hypertension"], ["ckd", "celiac", "ibs"], ids]
        for (n, conditions) in cases.enumerated() {
            let plan = intake(conditions, limits: conditions.contains("ckd") ? MineralLimits(potassiumMg: 2000, phosphorusMg: 900) : .none)
            let planner = WeekPlanner(plan: plan)
            let result = planner.fill(week, seed: UInt64(n))
            XCTAssertEqual(result.picks.count + result.gaps.count, 28, "\(conditions)")
            for pick in result.picks {
                XCTAssertTrue(pick.recipe.conditions.isSuperset(of: ConditionCatalog.normalized(conditions)), "\(conditions): \(pick.recipe.id)")
                let meal = pick.recipe.meal
                XCTAssertTrue(meal == pick.meal || Set([meal, pick.meal]) == [.lunch, .dinner], "\(pick.recipe.id) as \(pick.meal)")
            }
            for day in 0..<7 {
                let eaten = total(result.picks, day)
                for nutrient in TrendNutrient.allCases where plan.aim(nutrient) == .limit {
                    guard let limit = plan.target(nutrient) else { continue }
                    XCTAssertLessThanOrEqual(nutrient.value(in: eaten) ?? 0, limit + 0.01, "\(conditions) day \(day) \(nutrient)")
                }
            }
            if !result.gaps.isEmpty { XCTAssertFalse(result.notes.isEmpty, "\(conditions): gaps without a word") }
        }
    }

    func testDaysAreNearTheCalorieTarget() {
        for kcal in [1400.0, 1800, 2200, 2600] {
            for seed in UInt64(1)...3 {
                let result = WeekPlanner(plan: intake(["general"], kcal: kcal)).fill(week, seed: seed)
                XCTAssertEqual(result.gaps, [])
                XCTAssertEqual(result.lightDays, [], "\(kcal)")
                for day in 0..<7 { XCTAssertEqual(total(result.picks, day).kcal, kcal, accuracy: kcal * 0.12, "day \(day), seed \(seed)") }
            }
        }
    }

    func testKidneyPlansMentionDialysis() {
        XCTAssertTrue(WeekPlanner(plan: intake(["ckd"])).fill(week, seed: 1).notes.contains { $0.contains("dialysis") })
        XCTAssertFalse(WeekPlanner(plan: intake(["general"])).fill(week, seed: 1).notes.contains { $0.contains("dialysis") })
    }

    func testADayWithAHigherGoalGetsMore() {
        var days = week
        days[2].goalKcal = 2400
        let result = WeekPlanner(plan: intake(["general"])).fill(days, seed: 1)
        XCTAssertEqual(total(result.picks, 2).kcal, 2400, accuracy: 2400 * 0.12)
        XCTAssertLessThan(total(result.picks, 3).kcal, 2250)
    }

    func testVarietyAndLeftovers() {
        for seed in UInt64(1)...4 {
            let result = WeekPlanner(plan: intake(["general"])).fill(week, seed: seed)
            XCTAssertEqual(result.notes, [], "nothing to warn about with every recipe to choose from")
            let times = Dictionary(grouping: result.picks, by: \.recipe.id).mapValues(\.count)
            XCTAssertLessThanOrEqual(times.values.max() ?? 0, 2)
            for day in 0..<7 {
                let ids = result.picks.filter { $0.day == day }.map(\.recipe.id)
                XCTAssertEqual(Set(ids).count, ids.count, "the same thing twice in a day")
            }
            let foods = result.picks.map { PlannedFood(recipe: $0.recipe, day: $0.day, meal: $0.meal, servings: $0.servings) }
            XCTAssertTrue(CookedBatch.all(in: foods).contains { $0.foodIds.count > 1 }, "no leftovers were used")
        }
    }

    func testKidneyDiseaseWithDiabetesRepeatsOrLeavesGapsAndSaysSo() {
        let result = WeekPlanner(plan: intake(["ckd", "t2_diabetes"])).fill(week, seed: 3)
        XCTAssertFalse(result.picks.isEmpty)
        XCTAssertFalse(result.notes.isEmpty)
    }

    func testNothingFits() {
        let result = WeekPlanner(plan: intake(["eoe"]), styles: [.vegan, .lowCarb, .highProtein]).fill(week, seed: 1)
        XCTAssertEqual(result.picks, [])
        XCTAssertEqual(result.gaps.count, 28)
        XCTAssertTrue(result.notes.first?.contains("breakfast or lunch or dinner or snack") == true, "\(result.notes)")
    }

    func testStylesAndFoodsToAvoid() throws {
        let onion = RecipeFood.onion.fdcId
        let avoid = FoodsToAvoid(allergens: [.milk, .fish], foodIds: [onion])
        let planner = WeekPlanner(plan: intake(["general"]), styles: [.mediterranean, .glutenFree], avoid: avoid)
        XCTAssertFalse(planner.recipes.isEmpty)
        for pick in planner.fill(week, seed: 5).picks {
            XCTAssertTrue(pick.recipe.isMediterranean && !pick.recipe.hasGluten)
            XCTAssertTrue(Set(pick.recipe.allergens).isDisjoint(with: [.milk, .fish]))
            XCTAssertFalse(pick.recipe.ingredients.contains { $0.food.fdcId == onion })
        }
        let saved = try JSONDecoder().decode(FoodsToAvoid.self, from: JSONEncoder().encode(avoid))
        XCTAssertEqual(saved, avoid)
        XCTAssertEqual(avoid.summary, "2 allergens, 1 food")
    }

    /// A label is for one serving: two can hold too much potassium, carbs or FODMAPs.
    func testBiggerPortionsMustStillFit() {
        for conditions in [["ckd"], ["ibs"], ["t2_diabetes"]] {
            let plan = intake(conditions, kcal: 3200)
            for pick in WeekPlanner(plan: plan).fill(week, seed: 2).picks {
                XCTAssertTrue(pick.recipe.suits(plan, portion: pick.servings), "\(conditions): \(pick.servings) x \(pick.recipe.id)")
            }
        }
        XCTAssertTrue(WeekPlanner(plan: intake(["general"], kcal: 3000)).fill(week, seed: 2).picks.contains { $0.servings > 1 })
    }

    func testNeverAimsBelowTheSafeMinimum() {
        let result = WeekPlanner(plan: intake(["general"], kcal: 600)).fill(week, seed: 1)
        for day in 0..<7 { XCTAssertGreaterThan(total(result.picks, day).kcal, 1350 * 0.85) }
    }

    func testOnlyEmptyMealsAreFilledAndTheRestIsCounted() {
        let lunch = PlannedFood(day: 0, meal: .lunch, recipeId: nil, servings: 1,
                                nutrition: Nutrients(kcal: 900, satFatG: 10, sodiumMg: 1500))
        let unknown = PlannedFood(day: 1, meal: .dinner, recipeId: nil, servings: 1, nutrition: nil)
        let days = [WeekPlanner.Day(index: 0, foods: [lunch, unknown], wanted: Set(Meal.allCases)),
                    WeekPlanner.Day(index: 1, foods: [lunch, unknown], wanted: Set(Meal.allCases))]
        XCTAssertEqual(days[0].open, [.breakfast, .dinner, .snack])
        XCTAssertEqual(days[0].reserved, 0)
        XCTAssertEqual(days[1].reserved, 0.4)
        let plan = intake(["general"])
        let result = WeekPlanner(plan: plan).fill(days, planned: [lunch, unknown], seed: 4)
        XCTAssertEqual(Set(result.picks.filter { $0.day == 0 }.map(\.meal)), [.breakfast, .dinner, .snack])
        XCTAssertEqual(Set(result.picks.filter { $0.day == 1 }.map(\.meal)), [.breakfast, .lunch, .snack])
        XCTAssertLessThanOrEqual(total(result.picks, 0).sodiumMg, plan.targets.sodiumMg - 1500)
        XCTAssertEqual(total(result.picks, 0).kcal + 900, plan.targets.kcal, accuracy: plan.targets.kcal * 0.12)
        XCTAssertEqual(total(result.picks, 1).kcal, plan.targets.kcal * 0.6, accuracy: plan.targets.kcal * 0.12)
        XCTAssertTrue(result.notes.contains { $0.contains("room was left") })
    }

    func testTodayCountsTheDiaryOnce() {
        let eaten = PlannedFood(day: 2, meal: .breakfast, recipeId: nil, servings: 1, nutrition: Nutrients(kcal: 400), eaten: true)
        let day = WeekPlanner.Day(index: 2, foods: [eaten], wanted: Set(Meal.allCases),
                                  diary: (Nutrients(kcal: 700), [.breakfast, .lunch]), ahead: [.dinner, .snack])
        XCTAssertEqual(day.known.kcal, 700)
        XCTAssertEqual(day.open, [.dinner, .snack])
        XCTAssertEqual(day.reserved, 0)
    }

    func testALimitAlreadyReachedLeavesTheDayEmpty() {
        let salty = WeekPlanner.Day(index: 0, known: Nutrients(kcal: 500, sodiumMg: 2300), covered: [.breakfast], open: [.lunch, .dinner])
        let result = WeekPlanner(plan: intake(["general"])).fill([salty], seed: 1)
        XCTAssertEqual(result.picks, [])
        XCTAssertTrue(result.notes.contains { $0.contains("2 meals are left empty") }, "\(result.notes)")
    }

    func testFillingIsQuick() {
        let planner = WeekPlanner(plan: intake(["general"]))
        let start = Date()
        _ = planner.fill(week, seed: 11)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5, "debug build")
    }

    // MARK: leftovers and weeks

    func testBatchesFollowTheLeftovers() throws {
        let chili = try XCTUnwrap(RecipeLibrary.all.first { $0.servings == 4 && $0.meal == .dinner })
        func food(_ day: Int, _ servings: Double = 1) -> PlannedFood { PlannedFood(recipe: chili, day: day, meal: .dinner, servings: servings) }
        let batches = CookedBatch.all(in: [food(6), food(0, 1.5), food(1), food(3)])
        XCTAssertEqual(batches.map(\.day), [0, 6], "day 6 is too late for what was cooked on day 0")
        XCTAssertEqual(batches[0].servings, 3.5)
        XCTAssertEqual(batches[0].toCook, 4)
        XCTAssertEqual(CookedBatch.all(in: [food(0, 3), food(1, 2)]).count, 2, "only one serving was left")
    }

    func testWeekDaysAcrossADaylightSavingChange() throws {
        for zone in ["America/Sao_Paulo", "Europe/Berlin", "Pacific/Apia"] {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            calendar.firstWeekday = 2
            let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2018, month: 11, day: 4, hour: 15)))
            let week = PlanWeek(containing: date, calendar: calendar)
            XCTAssertEqual(week.keys, (29...31).map { "2018-10-\($0)" } + (1...4).map { "2018-11-0\($0)" }, zone)
            XCTAssertEqual(week.moved(byWeeks: 1, calendar: calendar).keys.first, "2018-11-05")
            XCTAssertEqual(week.moved(byWeeks: 1, calendar: calendar).moved(byWeeks: -1, calendar: calendar), week)
        }
    }

    func testMealsAhead() throws {
        let calendar = Calendar(identifier: .gregorian)
        func ahead(_ hour: Int) throws -> [Meal] {
            MealSlot.ahead(at: try XCTUnwrap(calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: hour))), calendar: calendar)
        }
        XCTAssertEqual(try ahead(7), Meal.allCases)
        XCTAssertEqual(try ahead(12), [.lunch, .dinner, .snack])
        XCTAssertEqual(try ahead(18), [.dinner, .snack])
        XCTAssertEqual(try ahead(22), [])
    }
}
