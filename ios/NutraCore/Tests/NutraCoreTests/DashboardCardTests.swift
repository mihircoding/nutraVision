import XCTest
@testable import NutraCore

final class DashboardCardTests: XCTestCase {
  func testTheDefaultIsShortAndFollowsTheConditions() {
    XCTAssertEqual(DashboardCard.recommended(conditions: ["general"]), [.checkIn, .nutrients, .weight, .fluids])
    XCTAssertEqual(DashboardCard.recommended(conditions: ["t2_diabetes"]), [.checkIn, .vitals, .nutrients, .weight, .fluids])
    XCTAssertEqual(DashboardCard.recommended(conditions: ["ckd"]), [.checkIn, .vitals, .nutrients, .fluids, .weight])
    XCTAssertEqual(DashboardCard.recommended(conditions: ["ibs"]), [.checkIn, .symptoms, .nutrients, .weight, .fluids])
    XCTAssertFalse(DashboardCard.recommended(conditions: ["pregnancy"]).contains(.weight))
    for condition in ConditionCatalog.all {
      let cards = DashboardCard.recommended(conditions: [condition.id])
      XCTAssertFalse(cards.contains(.streak), condition.id)
      XCTAssertLessThanOrEqual(cards.count, 5, condition.id)
    }
  }

  func testWhatSomeoneUsesEarnsItsCard() {
    var uses = DashboardCard.Uses()
    uses.vitals = true
    uses.mealGoals = true
    XCTAssertEqual(DashboardCard.recommended(conditions: [], uses: uses), [.checkIn, .vitals, .nutrients, .meals, .weight, .fluids])
  }

  func testOwnChoice() {
    XCTAssertEqual(DashboardCard.shown(saved: DashboardCard.encode([.weight, .checkIn]), conditions: ["ckd"]), [.weight, .checkIn])
    XCTAssertEqual(DashboardCard.shown(saved: DashboardCard.encode([]), conditions: ["ckd"]), [])
    XCTAssertEqual(DashboardCard.shown(saved: "weight,gone,weight", conditions: []), [.weight], "a card of another version")
  }

  func testAFluidLimitKeepsItsCard() {
    var uses = DashboardCard.Uses()
    uses.fluidLimit = true
    XCTAssertEqual(DashboardCard.shown(saved: "weight", conditions: [], uses: uses), [.weight, .fluids])
  }
}
