import XCTest
@testable import NutraCore

final class UsualFoodsTests: XCTestCase {
  private let now = Date(timeIntervalSince1970: 1_767_355_200)
  private var calendar: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
  }

  private func entry(_ key: String, _ meal: Meal, daysAgo: Double) -> UsualFoods.Entry {
    .init(id: UUID(), key: key, meal: meal, date: now.addingTimeInterval(-daysAgo * 86_400))
  }

  func testUsualFoodsOfThisMealComeFirst() {
    let pizza = entry("pizza", .dinner, daysAgo: 0)
    let toast = entry("toast", .breakfast, daysAgo: 1)
    let oats = entry("oats", .breakfast, daysAgo: 2)
    let coffeeAtLunch = entry("coffee", .lunch, daysAgo: 0.5)
    let coffee = entry("coffee", .breakfast, daysAgo: 3)
    let all = [pizza, coffeeAtLunch, toast, oats, coffee,
               entry("oats", .breakfast, daysAgo: 4), entry("oats", .breakfast, daysAgo: 5), entry("coffee", .breakfast, daysAgo: 9),
               entry("old", .breakfast, daysAgo: 100), entry("old", .breakfast, daysAgo: 101)]
    let (usual, recent) = UsualFoods.rank(all.shuffled(), for: .breakfast, now: now, calendar: calendar)
    XCTAssertEqual(usual, [oats.id, coffee.id], "most days first, with the portion of this meal")
    XCTAssertEqual(recent, [pizza.id, toast.id, all[8].id], "every other food once, newest first")
  }

  func testTwiceInOneDayIsNotAHabit() {
    let (usual, recent) = UsualFoods.rank([entry("tea", .snack, daysAgo: 1), entry("tea", .snack, daysAgo: 1.1)],
                                          for: .snack, now: now, calendar: calendar)
    XCTAssertEqual([usual.count, recent.count], [0, 1])
  }

  func testFoodKey() {
    XCTAssertEqual(FoodKey.of(name: " Oats ", brand: nil), FoodKey.of(name: "oats", brand: ""))
    XCTAssertNotEqual(FoodKey.of(name: "Oats", brand: "A"), FoodKey.of(name: "Oats", brand: "B"))
  }

  func testARecipesMineralsAreUnknownWhenOneIngredientsAre() {
    let banana = Nutrients(kcal: 105, carbsG: 27, potassiumMg: 422, phosphorusMg: 26)
    let milk = Nutrients(kcal: 90, potassiumMg: 300)
    let total = [banana, milk].completeSum()
    XCTAssertEqual(total.kcal, 195)
    XCTAssertEqual(total.potassiumMg, 722)
    XCTAssertNil(total.phosphorusMg)
    XCTAssertEqual([Nutrients]().completeSum(), .zero)
  }
}
