import XCTest
@testable import NutraCore

final class PatientFlagsTests: XCTestCase {
  func testFlags() {
    let t = Targets(kcal: 2000, proteinG: 100, carbsG: 250, fatG: 67, satFatG: 20, sodiumMg: 1500, fiberG: 28)
    let days = [Nutrients(kcal: 1900, satFatG: 10, sodiumMg: 1600), Nutrients(kcal: 2300, satFatG: 25, sodiumMg: 1400),
                Nutrients(kcal: 2000, sodiumMg: 1700)]
    XCTAssertEqual(PatientFlags.flags(days: days, targets: t, dailyGoalKcal: 2000).map(\.text),
                   ["Sodium over limit on 2 of 3 logged days", "Saturated fat over limit on 1 of 3 logged days", "Calories over goal on 1 of 3 logged days"])
    XCTAssertEqual(PatientFlags.flags(days: [], targets: t, dailyGoalKcal: 2000), [])
  }
}
