import XCTest
@testable import NutraCore

/// How much the planner has to choose from, for every condition and every pair of them. If a recipe is changed or loses
/// a condition and this fails, add another recipe for that pair. Raise a line when new recipes do better.
final class RecipeCoverageTests: XCTestCase {
    /// Left empty on purpose: kidney disease limits protein, and these need more of it. Only a care team can weigh that.
    private static let needsCareTeam: Set<String> = ["ckd+liver", "ckd+bodybuilding", "ckd+pregnancy"]

    private static let cases: [[String]] = {
        let ids = ConditionCatalog.all.map(\.id).filter { $0 != "general" }
        return ids.map { [$0] } + ids.enumerated().flatMap { i, a in ids[(i + 1)...].map { [a, $0] } }
    }()

    private struct Coverage {
        let counts: [Int]
        let kcal: Int
        let gaps: Int
        let lightDays: Int
        let notes: [String]
    }

    /// With the limits a kidney patient's care team often sets, the day is harder to fill.
    private func measure(_ ids: [String]) -> Coverage {
        let stats = BodyStats(sex: .unspecified, birthDate: nil, heightCm: nil, weightKg: nil, activity: .light)
        let targets = TargetCalculator.targets(stats: stats, conditionIds: ids, weeklyRateKg: 0)
        let limits = ids.contains("ckd") ? MineralLimits(potassiumMg: 2000, phosphorusMg: 900) : .none
        let planner = WeekPlanner(plan: IntakePlan(targets: targets, mineralLimits: limits, conditions: ids, sex: .unspecified))
        let week = planner.fill((0..<7).map { WeekPlanner.Day(index: $0) }, seed: 1)
        let kcal = week.picks.map { $0.recipe.perServing.kcal * $0.servings }.reduce(0, +) / 7
        return Coverage(counts: Meal.allCases.map { meal in planner.recipes.filter { $0.meal == meal }.count },
                        kcal: Int(kcal), gaps: week.gaps.count, lightDays: week.lightDays.count, notes: week.notes)
    }

    func testNoConditionOrPairFallsBack() throws {
        var floors: [String: [Int]] = [:]
        for line in Self.reached.split(separator: "\n") {
            let parts = line.split(separator: " ")
            floors[String(parts[0])] = parts.dropFirst().compactMap { Int($0) }
        }
        XCTAssertEqual(Set(floors.keys), Set(Self.cases.map { $0.joined(separator: "+") }), "a condition was added or removed")
        for ids in Self.cases {
            let name = ids.joined(separator: "+")
            let floor = try XCTUnwrap(floors[name])
            XCTAssertEqual(floor.count, 5, name)
            let now = measure(ids)
            for (i, meal) in Meal.allCases.enumerated() {
                XCTAssertGreaterThanOrEqual(now.counts[i], floor[i], "\(name): recipes for \(meal)")
            }
            // New recipes reshuffle the week a little.
            XCTAssertGreaterThanOrEqual(Double(now.kcal), Double(floor[4]) * 0.95, "\(name): average kcal a day")
            if Self.needsCareTeam.contains(name) {
                XCTAssertFalse(now.notes.isEmpty, "\(name): gaps without a word")
            } else {
                XCTAssertEqual(now.gaps, 0, "\(name): meals left empty")
            }
        }
    }

    func testKidneyDiseaseWithDiabetesHasAChoiceAtEveryMeal() {
        for diabetes in ["t1_diabetes", "t2_diabetes"] {
            let now = measure(["ckd", diabetes])
            for (meal, atLeast) in zip([Meal.breakfast, .lunch, .dinner, .snack], [3, 4, 4, 3]) {
                XCTAssertGreaterThanOrEqual(now.counts[Meal.allCases.firstIndex(of: meal) ?? 0], atLeast, "\(diabetes): \(meal)")
            }
            XCTAssertGreaterThan(now.kcal, 1350, "not under the least the app suggests")
        }
    }

    func testKidneyDaysReachTheCalorieTarget() {
        for ids in [["ckd"], ["hypertension", "ckd"], ["ckd", "celiac"]] {
            XCTAssertEqual(measure(ids).lightDays, 0, "\(ids)")
        }
    }

    /// Recipes that fit one serving, as breakfast lunch dinner snack, then the planned week's average kcal a day (of 2,000).
    private static let reached = """
    t2_diabetes 12 12 15 13 1702
    t1_diabetes 12 12 15 13 1702
    hypertension 18 19 23 16 1995
    heart_disease 17 19 23 16 2000
    high_cholesterol 16 18 21 16 2001
    ckd 8 8 9 8 1973
    liver 5 7 10 6 1990
    celiac 19 19 25 19 1995
    weight_loss 11 13 15 13 2007
    hypothyroid 11 14 17 10 2001
    ibs 8 7 13 10 1987
    ibd 6 3 7 6 1983
    eoe 7 5 9 7 1994
    bodybuilding 7 6 9 7 2001
    endurance 8 7 7 4 2006
    pregnancy 10 12 15 11 1994
    t2_diabetes+t1_diabetes 12 12 15 13 1702
    t2_diabetes+hypertension 11 11 14 12 1436
    t2_diabetes+heart_disease 11 11 14 12 1436
    t2_diabetes+high_cholesterol 10 11 14 12 1462
    t2_diabetes+ckd 4 4 4 4 1533
    t2_diabetes+liver 3 5 7 5 1630
    t2_diabetes+celiac 9 10 15 12 1673
    t2_diabetes+weight_loss 11 12 14 13 1741
    t2_diabetes+hypothyroid 7 9 12 9 1701
    t2_diabetes+ibs 3 3 6 7 1481
    t2_diabetes+ibd 2 2 2 3 1422
    t2_diabetes+eoe 2 2 3 3 1544
    t2_diabetes+bodybuilding 4 3 6 6 1750
    t2_diabetes+endurance 1 1 1 1 1258
    t2_diabetes+pregnancy 7 8 9 9 1580
    t1_diabetes+hypertension 11 11 14 12 1436
    t1_diabetes+heart_disease 11 11 14 12 1436
    t1_diabetes+high_cholesterol 10 11 14 12 1462
    t1_diabetes+ckd 4 4 4 4 1533
    t1_diabetes+liver 3 5 7 5 1630
    t1_diabetes+celiac 9 10 15 12 1673
    t1_diabetes+weight_loss 11 12 14 13 1741
    t1_diabetes+hypothyroid 7 9 12 9 1701
    t1_diabetes+ibs 3 3 6 7 1481
    t1_diabetes+ibd 2 2 2 3 1422
    t1_diabetes+eoe 2 2 3 3 1544
    t1_diabetes+bodybuilding 4 3 6 6 1750
    t1_diabetes+endurance 1 1 1 1 1258
    t1_diabetes+pregnancy 7 8 9 9 1580
    hypertension+heart_disease 17 19 23 15 1994
    hypertension+high_cholesterol 16 18 21 15 1999
    hypertension+ckd 8 8 9 7 1981
    hypertension+liver 4 7 8 4 1831
    hypertension+celiac 16 17 22 15 2000
    hypertension+weight_loss 10 12 14 12 1927
    hypertension+hypothyroid 9 13 15 9 1996
    hypertension+ibs 7 5 12 9 1850
    hypertension+ibd 5 3 6 5 1971
    hypertension+eoe 7 5 8 6 1992
    hypertension+bodybuilding 4 4 6 5 1887
    hypertension+endurance 6 5 5 2 2004
    hypertension+pregnancy 8 10 11 9 1990
    heart_disease+high_cholesterol 16 18 21 16 2001
    heart_disease+ckd 7 8 9 6 1978
    heart_disease+liver 4 7 8 4 1831
    heart_disease+celiac 15 17 22 15 1998
    heart_disease+weight_loss 10 12 14 12 1927
    heart_disease+hypothyroid 9 13 15 9 1996
    heart_disease+ibs 7 5 12 8 1893
    heart_disease+ibd 4 3 6 5 1961
    heart_disease+eoe 6 5 8 5 1974
    heart_disease+bodybuilding 4 4 6 5 1887
    heart_disease+endurance 6 5 5 3 2003
    heart_disease+pregnancy 8 10 11 10 1949
    high_cholesterol+ckd 7 8 8 6 1993
    high_cholesterol+liver 3 6 7 4 1898
    high_cholesterol+celiac 14 16 20 15 1999
    high_cholesterol+weight_loss 10 12 14 12 1971
    high_cholesterol+hypothyroid 8 12 14 9 1998
    high_cholesterol+ibs 7 4 10 8 1861
    high_cholesterol+ibd 4 2 4 5 1959
    high_cholesterol+eoe 5 4 6 5 1968
    high_cholesterol+bodybuilding 3 4 6 5 1894
    high_cholesterol+endurance 6 5 5 3 2003
    high_cholesterol+pregnancy 7 10 10 10 1985
    ckd+liver 0 0 0 1 186
    ckd+celiac 7 6 9 7 1966
    ckd+weight_loss 4 5 4 4 1507
    ckd+hypothyroid 5 6 6 4 1955
    ckd+ibs 4 2 8 5 1728
    ckd+ibd 3 1 3 4 1903
    ckd+eoe 4 2 5 5 1936
    ckd+bodybuilding 0 0 0 0 0
    ckd+endurance 2 2 2 1 1952
    ckd+pregnancy 0 0 0 0 0
    liver+celiac 5 7 10 6 1990
    liver+weight_loss 2 5 8 5 1961
    liver+hypothyroid 5 6 10 5 1994
    liver+ibs 2 3 5 4 1933
    liver+ibd 3 2 4 3 2009
    liver+eoe 2 2 4 3 1981
    liver+bodybuilding 4 3 6 5 1959
    liver+endurance 1 1 2 1 2014
    liver+pregnancy 4 6 9 5 1986
    celiac+weight_loss 8 11 15 12 1995
    celiac+hypothyroid 9 11 17 9 1997
    celiac+ibs 8 7 13 10 1987
    celiac+ibd 6 3 7 6 1983
    celiac+eoe 7 5 9 7 1994
    celiac+bodybuilding 6 6 8 7 1999
    celiac+endurance 8 6 6 4 2006
    celiac+pregnancy 8 11 14 11 2002
    weight_loss+hypothyroid 6 9 12 9 1989
    weight_loss+ibs 3 3 7 7 1841
    weight_loss+ibd 2 2 3 3 1953
    weight_loss+eoe 1 3 4 3 1944
    weight_loss+bodybuilding 3 3 7 6 1950
    weight_loss+endurance 1 1 2 1 1994
    weight_loss+pregnancy 6 8 9 9 1948
    hypothyroid+ibs 5 5 10 7 1971
    hypothyroid+ibd 5 3 6 4 1987
    hypothyroid+eoe 4 4 7 4 2003
    hypothyroid+bodybuilding 5 4 6 5 1981
    hypothyroid+endurance 3 4 4 2 1993
    hypothyroid+pregnancy 5 7 10 6 1994
    ibs+ibd 3 3 6 4 1933
    ibs+eoe 3 3 9 5 1952
    ibs+bodybuilding 1 3 3 4 1853
    ibs+endurance 3 2 3 2 1960
    ibs+pregnancy 2 3 5 5 1912
    ibd+eoe 4 3 6 6 2003
    ibd+bodybuilding 2 1 2 2 1999
    ibd+endurance 2 0 2 2 1984
    ibd+pregnancy 2 1 4 2 1985
    eoe+bodybuilding 2 2 3 2 1998
    eoe+endurance 3 1 3 2 2003
    eoe+pregnancy 2 2 4 2 1955
    bodybuilding+endurance 3 3 3 2 1995
    bodybuilding+pregnancy 6 5 7 6 2003
    endurance+pregnancy 4 4 5 2 1998
    """
}
