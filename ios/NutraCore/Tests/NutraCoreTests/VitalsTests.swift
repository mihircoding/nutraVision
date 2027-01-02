import XCTest
@testable import NutraCore

final class VitalsTests: XCTestCase {
  func testBloodPressureCategoriesUseTheHigherNumber() {
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 118, diastolic: 76), .normal)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 124, diastolic: 78), .elevated)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 118, diastolic: 82), .stage1)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 134, diastolic: 70), .stage1)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 128, diastolic: 92), .stage2)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 180, diastolic: 110), .stage2)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 181, diastolic: 100), .crisis)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 150, diastolic: 121), .crisis)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 70, diastolic: 40), .low)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 110, diastolic: 55), .low)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 90, diastolic: 60), .normal)
    XCTAssertEqual(BloodPressureCategory.classify(systolic: 85, diastolic: 95), .stage2)  // high outranks low
    XCTAssertEqual(VitalFlags.flags(bloodPressure: [(82, 50), (118, 76)], glucose: [], fluidDays: [], fluidLimitMl: nil).map(\.text),
                   ["Blood pressure under 90/60 once"])
  }

  func testGlucoseTargetsDependOnContext() {
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 50, context: .fasting), .veryLow)
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 64, context: .bedtime), .low)
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 120, context: .fasting), .inRange)
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 150, context: .fasting), .high)
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 150, context: .afterMeal), .inRange)
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 200, context: .afterMeal), .high)
    XCTAssertEqual(GlucoseCategory.classify(mgDl: 260, context: .afterMeal), .veryHigh)
    XCTAssertEqual(GlucoseContext(rawValue: "after_meal"), .afterMeal)
  }

  func testFlagsCountTheReadingsThatMatter() {
    let flags = VitalFlags.flags(
      bloodPressure: [(150, 95), (122, 78), (185, 100)],
      glucose: [(64, .bedtime), (110, .fasting), (270, .afterMeal), (52, .fasting)],
      fluidDays: [1400, 1700, 1800], fluidLimitMl: 1500)
    XCTAssertEqual(flags.map(\.isUrgent), [true, false, true, true, false])
    XCTAssertEqual(flags.map(\.text), [
      "Blood pressure over 180/120 once",
      "Blood pressure 140/90 or higher on 2 of 3 readings",
      "Low glucose (under 70) 2 times, including 1 under 54",
      "Glucose 250 or higher once",
      "Fluids over limit on 2 of 3 logged days",
    ])
    XCTAssertEqual(VitalFlags.flags(bloodPressure: [(118, 76)], glucose: [(100, .fasting)],
                                    fluidDays: [3000], fluidLimitMl: nil), [])
  }

  func testPregnancyHasLowerLimits() {
    func pressure(_ s: Int, _ d: Int) -> BloodPressureCategory { .classify(systolic: s, diastolic: d, pregnant: true) }
    XCTAssertEqual([pressure(160, 80), pressure(130, 110), pressure(159, 109), pressure(118, 76)], [.crisis, .crisis, .stage2, .normal])
    func sugar(_ mg: Double, _ when: GlucoseContext) -> GlucoseCategory { .classify(mgDl: mg, context: when, pregnant: true) }
    XCTAssertEqual([sugar(94, .fasting), sugar(95, .fasting), sugar(139, .afterMeal), sugar(140, .afterMeal), sugar(65, .fasting)],
                   [.inRange, .high, .inRange, .high, .low])
    let flags = VitalFlags.flags(bloodPressure: [(165, 112), (142, 88)], glucose: [(125, .fasting)], fluidDays: [], fluidLimitMl: nil, pregnant: true)
    XCTAssertEqual(flags.map(\.text), ["Blood pressure 160/110 or higher in pregnancy once",
                                       "Blood pressure 140/90 or higher in pregnancy on 2 of 2 readings",
                                       "Glucose above the usual pregnancy goals on 1 of 1 readings"])
    XCTAssertEqual(flags.map(\.isUrgent), [true, true, false])
  }

  func testGlucoseTypedInTheOtherUnit() {
    XCTAssertTrue(GlucoseUnitCheck.looksLikeOtherUnit(45, isMmol: true))    // 45 mg/dL is dangerously low
    XCTAssertTrue(GlucoseUnitCheck.looksLikeOtherUnit(110, isMmol: true))
    XCTAssertFalse(GlucoseUnitCheck.looksLikeOtherUnit(28, isMmol: true))
    XCTAssertTrue(GlucoseUnitCheck.looksLikeOtherUnit(6.1, isMmol: false))
    XCTAssertFalse(GlucoseUnitCheck.looksLikeOtherUnit(45, isMmol: false))
  }

  func testReadingSummary() {
    XCTAssertNil(ReadingSummary.bloodPressure([]))
    XCTAssertEqual(ReadingSummary.bloodPressure([(150, 95), (121, 78)]), "Average 136/87 over 2 readings")
    XCTAssertEqual(ReadingSummary.glucose(mgDl: [60, 70, 180, 200], format: { "\(Int($0))" }),
                   "50% from 70 to 180 (2 of 4 readings), 1 low")
    XCTAssertEqual(ReadingSummary.glucose(mgDl: [100], format: { "\(Int($0))" }), "100% from 70 to 180 (1 of 1 reading)")
  }
  func testGlucoseByTimeOfDay() {
    let format: (Double) -> String = { "\(Int($0.rounded()))" }
    let mixed: [(mgDl: Double, context: GlucoseContext)] = [(140, .fasting), (150, .fasting), (170, .afterMeal), (190, .afterMeal), (100, .bedtime)]
    XCTAssertEqual(ReadingSummary.glucoseByTime(mixed, format: format),
                   ["Fasting: average 145 (2 readings)", "1–2 h after a meal: average 180 (2 readings)"], "one bedtime reading is no average")
    XCTAssertEqual(ReadingSummary.glucoseByTime(Array(mixed.prefix(2)), format: format), [])
  }
  func testOnlyDangerousReadingsAreCheckedAgain() {
    XCTAssertEqual([54, 69, 70, 300].map { GlucoseCategory.classify(mgDl: $0, context: .other).recheckMinutes }, [15, 15, nil, nil])
    XCTAssertEqual(GlucoseCategory.veryLow.recheckMinutes, 15)
    XCTAssertEqual(BloodPressureCategory.allCases.filter { $0.recheckMinutes != nil }, [.crisis])
  }
}
