import XCTest
@testable import NutraCore

final class NutrientSourcesTests: XCTestCase {
  func testAddsUpTheSameFoodAndPutsTheMostFirst() {
    let s = NutrientSources(.sodium, in: [("Soup", Nutrients(kcal: 100, sodiumMg: 600)), ("Bread", Nutrients(kcal: 100, sodiumMg: 300)),
                                          ("bread ", Nutrients(kcal: 100, sodiumMg: 500)), ("Apple", Nutrients(kcal: 15)),
                                          ("Mystery stew", Nutrients(kcal: 400))])
    XCTAssertEqual(s.sources.map(\.name), ["Bread", "Soup"])
    XCTAssertEqual(s.sources.map(\.times), [2, 1])
    XCTAssertEqual(s.total, 1400)
    XCTAssertEqual(s.sources.reduce(0) { $0 + $1.share }, 1, accuracy: 0.0001)
    XCTAssertEqual(s.unlisted, 1)
  }

  func testNothingToShow() {
    let s = NutrientSources(.potassium, in: [("Tea", Nutrients())])
    XCTAssertTrue(s.sources.isEmpty)
    XCTAssertEqual(s.total, 0)
    XCTAssertEqual(s.unlisted, 1)
  }

  func testNetCarbs() {
    let beans = [(name: "Beans", nutrients: Nutrients(kcal: 200, carbsG: 40, fiberG: 15))]
    XCTAssertEqual(NutrientSources(.carbs, in: beans).total, 40)
    XCTAssertEqual(NutrientSources(.carbs, netCarbs: true, in: beans).total, 25)
  }
}
