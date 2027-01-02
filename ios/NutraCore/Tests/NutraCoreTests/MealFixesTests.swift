import XCTest
@testable import NutraCore

final class MealFixesTests: XCTestCase {
  func testAddedFatAmounts() {
    let oil = AddedFat.all[0]
    XCTAssertEqual(oil.nutrients(tablespoons: 1).kcal, 120, accuracy: 1)
    XCTAssertEqual(oil.nutrients(tablespoons: 1.0 / 3).kcal, 40, accuracy: 1)
    XCTAssertEqual(AddedFat.all[1].nutrients(tablespoons: 1).sodiumMg, 91, accuracy: 1)
  }

  func testEveryAddedFatAddsUp() {
    XCTAssertEqual(Set(AddedFat.all.map(\.fdc)).count, AddedFat.all.count)
    for fat in AddedFat.all {
      let n = fat.per100g
      XCTAssertEqual(n.kcal, 4 * n.proteinG + 4 * n.carbsG + 9 * n.fatG, accuracy: 0.08 * n.kcal, fat.name)
      XCTAssertLessThanOrEqual(n.satFatG, n.fatG)
      XCTAssertNotNil(n.potassiumMg)
    }
  }

  func testPresetsIncludeTheEstimateAndOnlyReadableSteps() {
    XCTAssertEqual(PortionPreset.allCases.map(\.rawValue), [0.5, 0.75, 1, 1.25, 1.5, 2])
    XCTAssertEqual(PortionPreset.same.title, "As estimated")
  }

  func testTextIsCutLikeTheServerCounts() {
    XCTAssertEqual(MealText.clipped("two eggs", to: 500), "two eggs")
    XCTAssertEqual(MealText.clipped("eggs", to: 3), "egg")
    XCTAssertEqual(MealText.clipped("a🍕b", to: 2), "a")
    XCTAssertEqual(MealText.clipped("a🍕b", to: 3), "a🍕")
    XCTAssertLessThanOrEqual(MealText.clipped(String(repeating: "👩‍🍳", count: 400), to: 500).utf16.count, 500)
  }

  func testUsableText() {
    XCTAssertTrue(MealText.isUsable("2 eggs"))
    XCTAssertFalse(MealText.isUsable(" . \n"))
    XCTAssertFalse(MealText.isUsable("a"))
  }
}
