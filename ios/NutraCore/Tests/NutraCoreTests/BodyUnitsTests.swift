import XCTest
@testable import NutraCore

final class BodyUnitsTests: XCTestCase {
    func testPoundsConvertBothWays() {
        XCTAssertEqual(WeightUnit.lb.value(fromKg: 100), 220.462, accuracy: 0.001)
        XCTAssertEqual(WeightUnit.lb.kg(from: 180), 81.647, accuracy: 0.001)
        XCTAssertEqual(WeightUnit.kg.kg(from: 82.5), 82.5)
        XCTAssertEqual(WeightUnit.lb.kg(from: WeightUnit.lb.value(fromKg: 71.3)), 71.3, accuracy: 1e-9)
    }

    func testOnlyTheUSDefaultsToPoundsAndFeet() {
        XCTAssertEqual(WeightUnit.standard(for: .us), .lb)
        XCTAssertEqual(WeightUnit.standard(for: .metric), .kg)
        XCTAssertEqual(WeightUnit.standard(for: .uk), .kg)
        XCTAssertEqual(HeightUnit.standard(for: .us), .ftIn)
        XCTAssertEqual(HeightUnit.standard(for: .metric), .cm)
    }

    /// 6 ft is 182.88 cm; floating point must not turn it into "5 ft 12 in".
    func testEveryHeightSplitsIntoLessThanTwelveInchesAndBack() {
        for total in 36...96 {
            let feet = Double(total / 12), inches = Double(total % 12)
            let split = HeightUnit.feetAndInches(cm: HeightUnit.cm(feet: feet, inches: inches))
            XCTAssertEqual(split.feet, feet)
            XCTAssertEqual(split.inches, inches, accuracy: 1e-9)
        }
        let split = HeightUnit.feetAndInches(cm: 182.8)  // 71.97 in: rounds up to 6 ft, not 5 ft 12 in
        XCTAssertEqual(split.feet, 6)
        XCTAssertEqual(split.inches, 0, accuracy: 1e-9)
    }

    func testBodyRangesRejectTypingSlips() {
        XCTAssertTrue(NumberInput.bodyWeightKg.contains(45))
        XCTAssertTrue(NumberInput.bodyWeightKg.contains(250))
        XCTAssertFalse(NumberInput.bodyWeightKg.contains(7.2))
        XCTAssertFalse(NumberInput.bodyWeightKg.contains(720))
        XCTAssertTrue(NumberInput.heightCm.contains(150))
        XCTAssertFalse(NumberInput.heightCm.contains(1.68))  // meters typed as centimeters
        XCTAssertFalse(NumberInput.heightCm.contains(1680))
    }
}
