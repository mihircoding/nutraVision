import XCTest
@testable import NutraCore

final class WeightLossTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_780_000_000)

  /// Weigh-ins given as (days ago, kg).
  private func find(_ list: [(Double, Double)]) -> RapidWeightLoss? {
    RapidWeightLoss.find(in: list.map { WeighIn(at: now.addingTimeInterval(-$0.0 * 86_400), kg: $0.1) }, now: now)
  }

  func testFivePercentInAMonth() {
    let loss = find([(28, 80), (14, 78), (0, 75.9)])
    XCTAssertEqual(loss?.flag { String(format: "%.1f kg", $0) }, DoctorFlag("Weight down 4.1 kg (5%) in 28 days"))
    XCTAssertNotNil(find([(0, 76), (28, 80)]), "exactly 5%, in any order")
  }

  func testSmallerSlowerOrOldLossesAreNot() {
    XCTAssertNil(find([(28, 80), (0, 76.5)]))
    XCTAssertNil(find([(33, 80), (0, 70)]), "over more than a month")
    XCTAssertNil(find([(20, 80), (9, 70)]), "the newest is over a week old")
    XCTAssertNil(find([(20, 80), (10, 74), (0, 79)]), "regained")
    XCTAssertNil(find([(0, 80)]))
    XCTAssertNil(find([]))
  }
}
