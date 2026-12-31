import XCTest
@testable import NutraCore

final class MineralsTests: XCTestCase {
  private let banana = Nutrients(kcal: 105, carbsG: 27, potassiumMg: 422, phosphorusMg: 26)
  private let unlisted = Nutrients(kcal: 200)

  func testUnknownIsNeverZero() throws {
    XCTAssertNil((unlisted + unlisted).potassiumMg)
    XCTAssertNil(unlisted.scaled(by: 2).potassiumMg)
    XCTAssertEqual((unlisted + banana).scaled(by: 2).potassiumMg, 844)
    XCTAssertEqual(MineralIntake(.potassium, in: [banana, unlisted, unlisted]).note, "2 foods don't list it")
    XCTAssertEqual(MineralIntake(.potassium, in: [banana, unlisted]).knownMg, 422)
    XCTAssertNil(MineralIntake(.potassium, in: [banana]).note)
    let json = String(data: try JSONEncoder().encode(unlisted), encoding: .utf8)!
    XCTAssertFalse(json.contains("potassium"))
    XCTAssertEqual(try JSONDecoder().decode(Nutrients.self, from: JSONEncoder().encode(banana)), banana)
  }

  private func eval(_ name: String, _ item: Nutrients, eaten: Double? = nil, _ limits: MineralLimits = .none) -> Verdict {
    HealthVerdict.evaluate(name: name, item: item, targets: .defaults, dailyGoalKcal: 2000,
                           consumed: Nutrients(potassiumMg: eaten), conditionIds: ["ckd"], mineralLimits: limits)
  }

  func testTheListedAmountDecides() {
    XCTAssertEqual(eval("Banana", banana).reasons.first?.text, "Higher in potassium, 422 mg: keep the portion small")
    XCTAssertEqual(eval("Banana", banana.scaled(by: 0.25)).level, .goodFit)
    XCTAssertEqual(eval("Banana", unlisted).level, .moderation, "no number: warn by name")
    XCTAssertEqual(eval("Banana\nRice", Nutrients(potassiumMg: 50)).level, .moderation, "the rice's number isn't the banana's")
  }

  func testLimits() {
    let limits = MineralLimits(potassiumMg: 2000, phosphorusMg: 800)
    XCTAssertEqual(eval("Stew", Nutrients(potassiumMg: 900), limits).reasons.first?.text, "High potassium, 900 mg, 45% of your daily limit")
    XCTAssertEqual(eval("Stew", Nutrients(potassiumMg: 300), eaten: 1800, limits).level, .notRecommended)
    XCTAssertEqual(eval("Stew", Nutrients(phosphorusMg: 900), limits).reasons.first?.text, "Puts you over today's phosphorus limit")
    XCTAssertEqual(eval("Rice", unlisted, eaten: 2500, limits).level, .goodFit, "its amount is unknown, which the app says separately")
    XCTAssertEqual(limits.counted(conditionIds: []), [.potassium, .phosphorus])
    XCTAssertEqual(MineralLimits.none.counted(conditionIds: ["ckd"]), [.potassium])
    XCTAssertEqual(MineralLimits.none.counted(conditionIds: ["celiac"]), [])
  }

  func testDoctorsSeeIt() {
    let limits = MineralLimits(potassiumMg: 400)
    XCTAssertEqual(PatientFlags.flags(days: [banana, unlisted], targets: .defaults, dailyGoalKcal: 2000, mineralLimits: limits).map(\.text),
                   ["Potassium over limit on 1 of 2 logged days"])
    var input = VisitSummary.Input(days: 30, targets: .defaults)
    input.foodDays = [banana, unlisted]
    input.mineralLimits = limits
    let food = VisitSummary.sections(input, formatGlucose: { "\($0)" }, formatWeight: { "\($0)" }).first { $0.title == "Food" }
    XCTAssertEqual(food?.lines.last, "Potassium: at least 422 mg (limit 400)")
  }
}
