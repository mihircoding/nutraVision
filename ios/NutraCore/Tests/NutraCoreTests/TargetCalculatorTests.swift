import XCTest
@testable import NutraCore

final class TargetCalculatorTests: XCTestCase {
  let now = ISO8601DateFormatter().date(from: "2026-11-04T12:00:00Z")!
  func d(_ s: String) -> Date { ISO8601DateFormatter().date(from: s + "T12:00:00Z")! }
  lazy var man = BodyStats(sex: .male, birthDate: d("1996-01-15"), heightCm: 180, weightKg: 80, activity: .moderate)

  func testBMR() { XCTAssertEqual(TargetCalculator.bmr(man, now: now), 1780) }
  func testGeneralMaintenance() {
    XCTAssertEqual(TargetCalculator.targets(stats: man, conditionIds: [], weeklyRateKg: 0, now: now),
                   Targets(kcal: 2760, proteinG: 138, carbsG: 345, fatG: 92, satFatG: 31, sodiumMg: 2300, fiberG: 28))
  }
  func testDiabetesPlusHypertensionLosing() {
    XCTAssertEqual(TargetCalculator.targets(stats: man, conditionIds: ["t2_diabetes", "hypertension"], weeklyRateKg: -0.5, now: now),
                   Targets(kcal: 2210, proteinG: 138, carbsG: 221, fatG: 86, satFatG: 15, sodiumMg: 1500, fiberG: 30))
  }
  func testFemaleFloor() {
    let s = BodyStats(sex: .female, birthDate: d("1966-06-01"), heightCm: 155, weightKg: 50, activity: .sedentary)
    XCTAssertEqual(TargetCalculator.targets(stats: s, conditionIds: [], weeklyRateKg: -1, now: now).kcal, 1200)
  }
  func testPregnancyIgnoresLossAndAdds300() {
    let s = BodyStats(sex: .female, birthDate: d("1998-03-10"), heightCm: 165, weightKg: 60, activity: .light)
    XCTAssertEqual(TargetCalculator.targets(stats: s, conditionIds: ["pregnancy"], weeklyRateKg: -0.5, now: now).kcal, 2130)
  }
  func testNoDeficitUnder18() {
    var s = BodyStats(sex: .male, birthDate: d("2010-01-15"), heightCm: 170, weightKg: 70, activity: .light)
    let keep = TargetCalculator.targets(stats: s, conditionIds: [], weeklyRateKg: 0, now: now).kcal
    XCTAssertEqual(TargetCalculator.targets(stats: s, conditionIds: [], weeklyRateKg: -1, now: now).kcal, keep)
    XCTAssertGreaterThan(TargetCalculator.targets(stats: s, conditionIds: [], weeklyRateKg: 0.5, now: now).kcal, keep)
    XCTAssertFalse(TargetCalculator.allowsWeightLoss(stats: s, conditionIds: [], now: now))
    s.birthDate = d("2008-11-03")  // 18 yesterday
    XCTAssertTrue(TargetCalculator.allowsWeightLoss(stats: s, conditionIds: [], now: now))
    XCTAssertFalse(TargetCalculator.allowsWeightLoss(stats: s, conditionIds: ["pregnancy"], now: now))
  }
  func testMissingStats() {
    let s = BodyStats(sex: .unspecified, birthDate: nil, heightCm: nil, weightKg: 70, activity: .light)
    XCTAssertEqual(TargetCalculator.targets(stats: s, conditionIds: [], weeklyRateKg: -1, now: now).kcal, 2000)
  }
  func testTargetsJSONKeys() throws {
    let json = String(data: try JSONEncoder().encode(Targets.defaults), encoding: .utf8)!
    XCTAssertTrue(json.contains("\"kcal_target\":2000"))
  }
  func testKidneyDiseaseCapsProteinWhateverIsPrimary() {
    let t = TargetCalculator.targets(stats: man, conditionIds: ["t2_diabetes", "ckd"], weeklyRateKg: 0, now: now)
    XCTAssertEqual(t.kcal, 2760)
    XCTAssertEqual(t.proteinG, 83)  // 12 %, not diabetes' 25 %
    // The rest keeps diabetes' 40:35 carbs to fat.
    XCTAssertEqual(t.carbsG / 40 * 4, t.fatG / 35 * 9, accuracy: 0.3)
    XCTAssertEqual(t.proteinG * 4 + t.carbsG * 4 + t.fatG * 9, t.kcal, accuracy: 10)
  }
  func testRealPaceStopsAtTheLowestSafeIntake() {
    let s = BodyStats(sex: .female, birthDate: d("1986-01-15"), heightCm: 160, weightKg: 60, activity: .sedentary)
    let slow = TargetCalculator.realWeeklyRateKg(stats: s, conditionIds: [], weeklyRateKg: -0.5, now: now)
    XCTAssertEqual(slow, -0.27, accuracy: 0.02)
    XCTAssertEqual(slow, TargetCalculator.realWeeklyRateKg(stats: s, conditionIds: [], weeklyRateKg: -1, now: now))
    XCTAssertEqual(TargetCalculator.realWeeklyRateKg(stats: man, conditionIds: [], weeklyRateKg: -0.5, now: now), -0.5)
    XCTAssertEqual(TargetCalculator.realWeeklyRateKg(stats: man, conditionIds: ["pregnancy"], weeklyRateKg: -0.5, now: now), 0)
    // Maintenance is already below the floor: the target can't lose weight at all.
    let small = BodyStats(sex: .female, birthDate: d("1946-01-15"), heightCm: 145, weightKg: 40, activity: .sedentary)
    XCTAssertEqual(TargetCalculator.realWeeklyRateKg(stats: small, conditionIds: [], weeklyRateKg: -0.5, now: now), 0)
  }
  func testTargetsAreHeldToSaneNumbers() {
    var t = Targets.defaults
    XCTAssertEqual(t.unusual, [])
    t.set(\.kcal, to: 1e20); t.set(\.sodiumMg, to: -5); t.set(\.fatG, to: .infinity)
    XCTAssertEqual([t.kcal, t.sodiumMg, t.fatG], [10_000, 0, 0])
    XCTAssertEqual(t.unusual, ["Calories 10000 kcal", "Sodium 0 mg"])
  }
  func testEditingOneTargetKeepsTheDoctorsOthers() {
    let base = Targets(kcal: 1790, proteinG: 90, carbsG: 220, fatG: 60, satFatG: 13, sodiumMg: 2300, fiberG: 28)
    var edited = base
    edited.sodiumMg = 2000
    let doctors = Targets(kcal: 1800, proteinG: 60, carbsG: 250, fatG: 62, satFatG: 13, sodiumMg: 2300, fiberG: 28)
    var expected = doctors
    expected.sodiumMg = 2000
    XCTAssertEqual(doctors.applyingChanges(from: base, to: edited), expected)
  }
}
