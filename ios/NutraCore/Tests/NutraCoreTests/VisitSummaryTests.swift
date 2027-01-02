import XCTest
@testable import NutraCore

final class VisitSummaryTests: XCTestCase {
  private let targets = Targets(kcal: 1800, proteinG: 90, carbsG: 200, fatG: 60, satFatG: 13, sodiumMg: 1500, fiberG: 28)

  private func sections(_ input: VisitSummary.Input) -> [String: [String]] {
    let list = VisitSummary.sections(input, formatGlucose: { "\(Int($0)) mg/dL" }, formatWeight: { "\(($0 * 10).rounded() / 10) kg" })
    return Dictionary(uniqueKeysWithValues: list.map { ($0.title, $0.lines) })
  }

  func testNothingLoggedIsSaidAndNeverShownAsZero() {
    let s = sections(.init(days: 30, targets: targets))
    XCTAssertNil(s["To discuss"])
    XCTAssertNil(s["Drinks logged"])
    for title in ["Blood pressure", "Blood sugar", "Weight", "Symptoms", "Food"] {
      XCTAssertEqual(s[title], ["Nothing logged"], title)
    }
  }

  func testAFullMonth() {
    var input = VisitSummary.Input(days: 30, targets: targets)
    input.bloodPressure = [(150, 95), (130, 85)]
    input.glucose = [(50, .fasting), (150, .afterMeal)]
    let now = Date(timeIntervalSince1970: 1_780_000_000)
    input.weights = [WeighIn(at: now, kg: 82), WeighIn(at: now.addingTimeInterval(86_400), kg: 80.5)]
    input.symptoms = [SymptomEntry(time: now, symptoms: [.bloating, .gas], severity: 4),
                      SymptomEntry(time: now, symptoms: [.gas], severity: 6)]
    input.foodDays = [Nutrients(kcal: 1700, proteinG: 80, sodiumMg: 1400), Nutrients(kcal: 1900, proteinG: 100, sodiumMg: 2000)]
    input.fluidDays = [1000, 2000]
    input.fluidLimitMl = 1500
    let s = sections(input)
    XCTAssertEqual(s["To discuss"]?.first, "Low glucose (under 70) once, including 1 under 54", "urgent first")
    XCTAssertEqual(s["To discuss"]?.contains("Fluids over limit on 1 of 2 logged days"), true)
    XCTAssertEqual(s["Blood pressure"], ["Average 140/90 over 2 readings", "Systolic 130 to 150, diastolic 85 to 95 mmHg"])
    XCTAssertEqual(s["Blood sugar"]?.last, "Lowest 50 mg/dL, highest 150 mg/dL")
    XCTAssertEqual(s["Weight"], ["Latest 80.5 kg, down 1.5 kg since the first weigh-in"])
    XCTAssertEqual(s["Symptoms"], ["Gas: 2 times", "Bloating: 1 time", "Worst severity 6 of 10"])
    XCTAssertEqual(s["Food"]?[2], "Protein: 90 g (target 90)")
    XCTAssertEqual(s["Drinks logged"]?.first?.hasSuffix("ml a day over 2 days; daily limit 1,500 ml"), true)
  }

  func testDrinksAreMeasuredInMilliliters() {
    for ml in ["355 ml", "1 can (355 ml)", "250ml", "1 bottle (500 mL)"] { XCTAssertEqual(AmountUnit.of(servingDesc: ml), "ml", ml) }
    for g in ["100 g", "1 cup (240 g)", "30 g with 125 ml milk", "1 egg", "", "30g"] { XCTAssertEqual(AmountUnit.of(servingDesc: g), "g", g) }
  }
}
