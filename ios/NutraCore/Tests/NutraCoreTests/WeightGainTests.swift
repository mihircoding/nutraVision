import XCTest
@testable import NutraCore

final class WeightGainTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_780_000_000)

  /// Weigh-ins given as (days ago, kg).
  private func find(_ list: [(Double, Double)], _ conditions: [String] = ["heart_disease"]) -> RapidWeightGain? {
    RapidWeightGain.find(in: list.map { WeighIn(at: now.addingTimeInterval(-$0.0 * 86_400), kg: $0.1) }, conditions: conditions, now: now)
  }

  func testFastGainIsFound() {
    XCTAssertEqual(find([(1, 80), (0, 81.4)])?.days, 1)
    let week = find([(6, 80), (3, 81), (0, 82.3)])
    XCTAssertEqual(week?.days, 6)
    XCTAssertEqual(week?.kg ?? 0, 2.3, accuracy: 0.001)
    XCTAssertNotNil(find([(0, 82.3), (6, 80)]), "in any order")
  }

  func testSlowGainOldWeighInsAndRecoveryAreNot() {
    XCTAssertNil(find([(6, 80), (0, 81.5)]), "3 lb takes a day, not a week")
    XCTAssertNil(find([(1, 80), (0, 81.2)]))
    XCTAssertNil(find([(0.4, 80), (0, 81.5)]), "morning and evening of one day")
    XCTAssertNotNil(find([(0.4, 80), (0, 82.5)]), "5 lb counts even then")
    XCTAssertNil(find([(10, 80), (0, 84)]), "nothing within a week to compare with")
    XCTAssertNil(find([(9, 80), (8, 83)]), "the newest is over a week old")
    XCTAssertNil(find([(4, 80), (2, 83), (0, 80.4)]), "down again")
    XCTAssertNil(find([(0, 80)]))
    XCTAssertNil(find([]))
  }

  func testOnlyForConditionsThatHoldFluid() {
    XCTAssertNil(find([(1, 80), (0, 83)], ["bodybuilding"]))
    XCTAssertNotNil(find([(1, 80), (0, 83)], ["t2_diabetes", "ckd"]))
    for id in RapidWeightGain.conditionIds { XCTAssertEqual(ConditionCatalog.condition(id: id).id, id) }
  }

  func testWording() {
    let gain = RapidWeightGain(kg: 2.3, days: 6)
    XCTAssertEqual(gain.flag { "\($0) kg" }, DoctorFlag("Weight up 2.3 kg in 6 days, possible fluid", urgent: true))
    XCTAssertTrue(RapidWeightGain(kg: 1.5, days: 1).advice { "\($0) kg" }.hasPrefix("Your weight went up 1.5 kg in a day."))
  }

  func testItLeadsTheVisitSummary() {
    var input = VisitSummary.Input(days: 30, targets: .defaults)
    input.conditions = ["heart_disease"]
    input.weights = [WeighIn(at: Date().addingTimeInterval(-86_400), kg: 80), WeighIn(at: Date(), kg: 82)]
    let first = VisitSummary.sections(input, formatGlucose: { "\($0)" }, formatWeight: { "\($0) kg" }).first
    XCTAssertEqual(first?.lines, ["Weight up 2.0 kg in a day, possible fluid"])
  }
}
