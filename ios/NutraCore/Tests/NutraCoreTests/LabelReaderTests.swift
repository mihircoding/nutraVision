import XCTest
@testable import NutraCore

final class LabelReaderTests: XCTestCase {
  /// Each row's pieces of text at the given places across.
  private func label(_ rows: [[(String, Double)]], slope: Double = 0) -> [LabelText] {
    rows.enumerated().flatMap { i, row in
      row.map { text, x in
        let width = Double(text.count) * 0.012, y = 0.05 + Double(i) * 0.03
        return LabelText(text, minX: x, maxX: x + width, leftY: y + slope * x, rightY: y + slope * (x + width), height: 0.02)
      }
    }
  }
  private func lines(_ text: String) -> [LabelText] { label(text.split(separator: "\n").map { [(String($0), 0.05)] }) }
  private func read(_ text: String, file: StaticString = #filePath, line: UInt = #line) throws -> LabelReading {
    try XCTUnwrap(LabelReader.read(lines(text)), file: file, line: line)
  }
  private func values(_ text: String, file: StaticString = #filePath, line: UInt = #line) throws -> [LabelNutrient: Double] {
    try read(text, file: file, line: line).columns[0].values
  }
  /// `text` among readable lines for the other nutrients.
  private func value(_ nutrient: LabelNutrient, _ text: String, file: StaticString = #filePath, line: UInt = #line) throws -> Double? {
    let others: [(LabelNutrient, String)] = [(.calories, "Calories 230"), (.fat, "Total Fat 8g 10%"), (.protein, "Protein 3g"), (.carbs, "Total Carbohydrate 37g 13%")]
    return try values((others.filter { $0.0 != nutrient }.map(\.1) + [text]).joined(separator: "\n"), file: file, line: line)[nutrient]
  }

  private let usNew = """
    Nutrition Facts
    8 servings per container
    Serving size 2/3 cup (55g)
    Amount per serving
    Calories 230
    % Daily Value*
    Total Fat 8g 10%
    Saturated Fat 1g 5%
    Trans Fat 0g
    Cholesterol 0mg 0%
    Sodium 160mg 7%
    Total Carbohydrate 37g 13%
    Dietary Fiber 4g 14%
    Total Sugars 12g
    Includes 10g Added Sugars 20%
    Protein 3g
    Vitamin D 2mcg 10%
    Calcium 260mg 20%
    Iron 8mg 45%
    Potassium 235mg 6%
    * The % Daily Value (DV) tells you how much a nutrient in a serving of food contributes to a daily diet. 2,000 calories a day is used for general nutrition advice.
    """
  private let usNewValues: [LabelNutrient: Double] = [
    .calories: 230, .fat: 8, .saturatedFat: 1, .sodium: 160, .carbs: 37, .fiber: 4, .sugar: 12, .protein: 3, .potassium: 235]

  // MARK: US

  func testNewUSLabel() throws {
    let r = try read(usNew)
    XCTAssertEqual(r.columns, [.init(basis: .serving, values: usNewValues)])
    XCTAssertEqual(r.servingDesc, "2/3 cup (55 g)")
    XCTAssertEqual(r.servingAmount, 55)
    XCTAssertEqual(r.servingsPerContainer, 8)
    XCTAssertEqual(r.columns[0].missing, [])
    XCTAssertFalse(r.columns[0].values.lookWrong)
  }

  func testOldUSLabelIgnoresCaloriesFromFatAndTheDailyLimitsBelow() throws {
    let r = try read("""
      Nutrition Facts
      Serving Size 1 cup (228g)
      Servings Per Container 2
      Amount Per Serving
      Calories 250 Calories from Fat 110
      % Daily Value*
      Total Fat 12g 18%
      Saturated Fat 3g 15%
      Trans Fat 3g
      Cholesterol 30mg 10%
      Sodium 470mg 20%
      Total Carbohydrate 31g 10%
      Dietary Fiber 0g 0%
      Sugars 5g
      Protein 5g
      Vitamin A 4% Vitamin C 2%
      * Percent Daily Values are based on a 2,000 calorie diet.
      Calories: 2,000 2,500
      Total Fat Less than 65g 80g
      Sodium Less than 2,400mg 2,400mg
      Potassium 3,500mg 3,500mg
      """)
    XCTAssertEqual(r.columns, [.init(basis: .serving, values: [
      .calories: 250, .fat: 12, .saturatedFat: 3, .sodium: 470, .carbs: 31, .fiber: 0, .sugar: 5, .protein: 5])])
    XCTAssertEqual(r.servingDesc, "1 cup (228 g)")
    XCTAssertEqual(r.servingsPerContainer, 2)
  }

  func testALineTheFootnoteHasButTheLabelLostStaysMissing() throws {
    let v = try values("""
      Calories 250
      Total Fat 12g
      Protein 5g
      *Percent Daily Values are based on a 2,000 calorie diet.
      Sodium Less than 2,400mg
      Dietary Fiber 25g 30g
      """)
    XCTAssertNil(v[.sodium])
    XCTAssertNil(v[.fiber])
  }

  func testPiecesOfALineFoundSeparatelyAndInAnyOrder() throws {
    let rows: [[(String, Double)]] = [
      [("10%", 0.8), ("8g", 0.35), ("Total Fat", 0.05)], [("Sodium", 0.05), ("7%", 0.8), ("160mg", 0.3)],
      [("Calories", 0.05), ("230", 0.7)], [("Protein", 0.05), ("3g", 0.3)]]
    XCTAssertEqual(LabelReader.read(label(rows).reversed())?.columns[0].values, [.fat: 8, .sodium: 160, .calories: 230, .protein: 3])
  }

  func testTiltedPhoto() throws {
    let rows = usNew.split(separator: "\n").map { line -> [(String, Double)] in
      let words = line.trimmingCharacters(in: .whitespaces)
      guard let cut = words.range(of: #"\d+%$"#, options: .regularExpression) else { return [(words, 0.05)] }
      return [(String(words[..<cut.lowerBound]), 0.05), (String(words[cut]), 0.85)]
    }
    for slope in [-0.15, 0.1] { XCTAssertEqual(LabelReader.read(label(rows, slope: slope))?.columns[0].values, usNewValues, "\(slope)") }
  }

  func testLargeCaloriesOnARowOfTheirOwn() throws {
    XCTAssertEqual(try values("Amount per serving\nCalories\n230\nTotal Fat 8g\nProtein 3g")[.calories], 230)
    var texts = lines("Total Fat 8g\nProtein 3g")
    texts.append(LabelText("Calories", minX: 0.05, maxX: 0.3, leftY: 0.5, rightY: 0.5, height: 0.04))
    texts.append(LabelText("230", minX: 0.7, maxX: 0.9, leftY: 0.49, rightY: 0.49, height: 0.06))
    XCTAssertEqual(LabelReader.read(texts)?.columns[0].values[.calories], 230)
  }

  func testPerServingAndPerContainer() throws {
    let r = try XCTUnwrap(LabelReader.read(label([
      [("2 servings per container", 0.05)], [("Serving size 1 cup (255g)", 0.05)],
      [("Per serving", 0.4), ("Per container", 0.7)],
      [("Calories", 0.05), ("220", 0.42), ("440", 0.72)],
      [("Total Fat", 0.05), ("5g", 0.4), ("6%", 0.55), ("10g", 0.7), ("13%", 0.85)],
      [("Saturated Fat", 0.05), ("2g", 0.4), ("10%", 0.55), ("4g", 0.7), ("20%", 0.85)],
      [("Sodium", 0.05), ("240mg", 0.4), ("10%", 0.55), ("480mg", 0.7), ("21%", 0.85)],
      [("Total Carb.", 0.05), ("35g", 0.4), ("13%", 0.55), ("70g", 0.7), ("25%", 0.85)],
      [("Protein", 0.05), ("18g", 0.7)],  // the first one wasn't read
    ])))
    XCTAssertEqual(r.columns.map(\.basis), [.serving, .container])
    XCTAssertEqual(r.columns[0].values, [.calories: 220, .fat: 5, .saturatedFat: 2, .sodium: 240, .carbs: 35])
    XCTAssertEqual(r.columns[1].values, [.calories: 440, .fat: 10, .saturatedFat: 4, .sodium: 480, .carbs: 70, .protein: 18])
    XCTAssertEqual(r.columns[0].missing, [.sugar, .fiber, .protein])
    XCTAssertEqual(r.serving(of: r.columns[1]).desc, "1 container (510 g)")
    XCTAssertEqual(r.serving(of: r.columns[1]).amount, 510)
  }

  func testCerealWithMilkKeepsOnlyTheFirstColumn() throws {
    let r = try read("""
      Serving size 1 cup (39g)
      Calories 140 210
      Total Fat 2.5g 3% 2.5g 3%
      Sodium 190mg 8% 260mg 11%
      Protein 5g 11g
      """)
    XCTAssertEqual(r.columns, [.init(basis: .serving, values: [.calories: 140, .fat: 2.5, .sodium: 190, .protein: 5])])
  }

  func testWideLabelWithTwoNutrientsOnALine() throws {
    let v = try values("""
      Calories 90 Total Fat 2g 3% Total Carb. 15g 5%
      Sat. Fat 1g 5% Fiber 2g 8% Cholest. 0mg 0%
      Sodium 75mg 3% Total Sugars 7g Incl. 6g Added Sugars 12% Protein 1g
      """)
    XCTAssertEqual(v, [.calories: 90, .fat: 2, .carbs: 15, .saturatedFat: 1, .fiber: 2, .sodium: 75, .sugar: 7, .protein: 1])
  }

  // MARK: Slips

  func testOForZeroAndOtherLookalikes() throws {
    for (line, expected) in [("Saturated Fat Og 0%", 0.0), ("Saturated Fat O g", 0), ("Saturated Fat 1Og", 10), ("Saturated Fat 0.Sg", 0.5),
                             ("Saturated Fat lg 5%", 1), ("Saturated Fat I.5g", 1.5)] {
      XCTAssertEqual(try value(.saturatedFat, line), expected, line)
    }
    for (line, expected) in [("Sodium Omg 0%", 0.0), ("Sodium 16Omg 7%", 160), ("Sodium 1SOmg", 150), ("Sodium l60mg", 160)] {
      XCTAssertEqual(try value(.sodium, line), expected, line)
    }
    XCTAssertEqual(try value(.calories, "Calories 23O"), 230)
    XCTAssertEqual(try value(.calories, "Calories O"), 0)
  }

  func testNineForG() throws {
    for (line, expected) in [("Total Fat 89 10%", 8.0), ("Total Fat 129", 12), ("Total Fat 0.59", 0.5), ("Total Fat 8 9 10%", 8), ("Total Fat 8q", 8),
                             ("Total Fat 99", 9), ("Total Fat 9g", 9), ("Total Fat 19g", 19)] {
      XCTAssertEqual(try value(.fat, line), expected, line)
    }
    XCTAssertNil(try value(.fat, "Total Fat 9 10%"), "a lone 9 can be a g whose number was lost")
    XCTAssertEqual(try value(.sodium, "Sodium 160m9 7%"), 160)
    XCTAssertEqual(try value(.sodium, "Sodium 160rng"), 160)
    XCTAssertEqual(try value(.sodium, "Sodium 160mq"), 160)
    XCTAssertEqual(try read(usNew.replacingOccurrences(of: "2/3 cup (55g)", with: "1 bar (409)")).servingDesc, "1 bar (40 g)")
  }

  func testAPercentageIsNeverTheAmount() throws {
    XCTAssertNil(try value(.sodium, "Sodium 7%"))
    XCTAssertNil(try value(.sodium, "Sodium 7 %"))
    XCTAssertNil(try value(.potassium, "Potassium 6%"))
    XCTAssertEqual(try value(.sodium, "Sodium 160mg7%"), 160)
    XCTAssertEqual(try value(.sodium, "Sodium 160mg 7"), 160)
  }

  func testMisspelledAndGluedNames() throws {
    XCTAssertEqual(try value(.sodium, "Sodiurn 160mg"), 160)
    XCTAssertEqual(try value(.sodium, "Sodium160mg7%"), 160)
    XCTAssertEqual(try value(.protein, "Prote1n 3g"), 3)
    XCTAssertEqual(try value(.protein, "Protein3g"), 3)
    XCTAssertEqual(try value(.fat, "Tota1 Fat8g"), 8)
    XCTAssertEqual(try value(.carbs, "Total Carbohydrale 37g"), 37)
    XCTAssertEqual(try value(.saturatedFat, "Saturaled Fat 1g"), 1)
    XCTAssertNil(try value(.saturatedFat, "Unsaturated Fat 6g"))
    XCTAssertNil(try value(.saturatedFat, "Polyunsaturated Fat 6g"))
    XCTAssertNil(try value(.fat, "Monounsaturated Fat 6g"))
  }

  func testLessThanGivesTheUpperEnd() throws {
    XCTAssertEqual(try value(.fiber, "Dietary Fiber less than 1g 3%"), 1)
    XCTAssertEqual(try value(.fiber, "Dietary Fiber <1g"), 1)
    XCTAssertEqual(try value(.sodium, "Sodium less than 5mg"), 5)
  }

  func testThousandsAndOtherUnits() throws {
    XCTAssertEqual(try value(.sodium, "Sodium 1,240mg 54%"), 1240)
    XCTAssertEqual(try value(.sodium, "Sodium 1.2g"), 1200)
    XCTAssertNil(try value(.sodium, "Sodium 160g"), "a lost m, or something else: ask")
    XCTAssertEqual(try value(.protein, "Protein 500mg"), 0.5)
    XCTAssertEqual(try value(.phosphorus, "Phosphorus 250mg 20%"), 250)
  }

  func testALostDecimalPointIsLeftOut() throws {
    let v = try values("Serving size 1 oz (28g)\nCalories 160\nTotal Fat 145g\nProtein 2g\nTotal Carbohydrate 15g")
    XCTAssertNil(v[.fat])
    XCTAssertEqual(v[.protein], 2)
  }

  func testNumbersThatContradictEachOther() {
    let good: [LabelNutrient: Double] = [.calories: 230, .fat: 8, .carbs: 37, .protein: 3, .fiber: 4, .sugar: 12, .saturatedFat: 1]
    XCTAssertFalse(good.lookWrong)
    for (nutrient, wrong) in [(LabelNutrient.calories, 23.0), (.calories, 530), (.fat, 80), (.sugar, 42), (.saturatedFat, 9)] {
      XCTAssertTrue(good.merging([nutrient: wrong]) { $1 }.lookWrong, "\(nutrient) \(wrong)")
    }
    XCTAssertFalse([LabelNutrient.calories: 230].lookWrong)
    XCTAssertFalse([LabelNutrient.calories: 0, .fat: 0, .carbs: 0, .protein: 0].lookWrong)
  }

  // MARK: UK and EU

  func testPer100gAndPerPortionWithSalt() throws {
    let r = try XCTUnwrap(LabelReader.read(label([
      [("Typical values", 0.05), ("per 100g", 0.45), ("per 30g serving", 0.7)],
      [("Energy", 0.05), ("1555kJ / 368kcal", 0.42), ("467kJ / 110kcal", 0.7)],
      [("Fat", 0.05), ("3.4g", 0.45), ("1.0g", 0.7)],
      [("of which saturates", 0.05), ("0.6g", 0.45), ("0.2g", 0.7)],
      [("Carbohydrate", 0.05), ("67g", 0.45), ("20g", 0.7)],
      [("of which sugars", 0.05), ("2.4g", 0.45), ("0.7g", 0.7)],
      [("Fibre", 0.05), ("12g", 0.45), ("3.6g", 0.7)],
      [("Protein", 0.05), ("12g", 0.45), ("3.6g", 0.7)],
      [("Salt", 0.05), ("0.73g", 0.45), ("0.22g", 0.7)],
      [("Reference intake of an average adult (8400kJ / 2000kcal)", 0.05)],
    ])))
    XCTAssertEqual(r.columns.map(\.basis), [.per100g, .serving])
    XCTAssertEqual(r.columns[0].values, [.calories: 368, .fat: 3.4, .saturatedFat: 0.6, .carbs: 67, .sugar: 2.4, .fiber: 12, .protein: 12, .sodium: 292])
    XCTAssertEqual(r.columns[1].values, [.calories: 110, .fat: 1, .saturatedFat: 0.2, .carbs: 20, .sugar: 0.7, .fiber: 3.6, .protein: 3.6, .sodium: 88])
    XCTAssertEqual(r.servingDesc, "1 serving (30 g)")
    XCTAssertEqual(r.serving(of: r.columns[0]).desc, "100 g")
    XCTAssertEqual(r.serving(of: r.columns[0]).amount, 100)
  }

  func testDecimalCommas() throws {
    let v = try values("per 100 g\nEnergy 1.046 kJ / 250 kcal\nFat 3,5 g\nof which saturates 0,4 g\nSalt 1,25 g")
    XCTAssertEqual(v, [.calories: 250, .fat: 3.5, .saturatedFat: 0.4, .sodium: 500])
  }

  func testOnlyKilojoules() throws {
    XCTAssertEqual(try values("per 100 g\nEnergy 1046 kJ\nFat 3.5 g\nProtein 4 g")[.calories], 250)
  }

  func testKcalOnTheNextLine() throws {
    XCTAssertEqual(try values("per 100 g\nEnergy 1000 kJ\n250 kcal\nFat 3.5 g\nProtein 4 g")[.calories], 250)
  }

  func testUnitsBesideTheNames() throws {
    let v = try values("per 100 g\nEnergy (kJ/kcal) 1046/250\nFat (g) 19\nof which saturates (g) 9\nProtein (g) 8.9\nSalt (g) 0.5")
    XCTAssertEqual(v, [.calories: 250, .fat: 19, .saturatedFat: 9, .protein: 8.9, .sodium: 200])
  }

  func testDrinkPer100ml() throws {
    let r = try read("per 100ml\nEnergy 180kJ 42kcal\nFat 0g\nCarbohydrate 10.6g\nof which sugars 10.6g\nProtein 0g\nSalt 0g")
    XCTAssertEqual(r.columns[0].basis, .per100ml)
    XCTAssertEqual(r.columns[0].values[.calories], 42)
    XCTAssertEqual(r.columns[0].values[.sodium], 0)
    XCTAssertEqual(r.serving(of: r.columns[0]).desc, "100 ml")
  }

  func testSodiumWinsOverSalt() throws {
    XCTAssertEqual(try values("per 100 g\nEnergy 250 kcal\nFat 3.5 g\nSalt 1.3 g\nSodium 0.5 g")[.sodium], 500)
  }

  // MARK: Serving sizes

  func testServingSizes() throws {
    let rest = "\nCalories 120\nTotal Fat 2g\nProtein 3g"
    for (line, desc, amount, unit) in [
      ("Serving size 1 can (355mL)", "1 can (355 ml)", 355.0, "ml"), ("Serving size 2 cookies (1 oz/28g)", "2 cookies (1 oz/28 g)", 28, "g"),
      ("Serving size\n28 crackers (30g)", "28 crackers (30 g)", 30, "g"), ("Serving Size: 30 g", "30 g", 30, "g"),
      ("Serving size 2 tbsp (3Og)", "2 tbsp (30 g)", 30, "g"),
    ] {
      let r = try read(line + rest)
      XCTAssertEqual(r.servingDesc, desc)
      XCTAssertEqual(r.servingAmount, amount)
      XCTAssertEqual(r.servingUnit, unit)
    }
    let plain = try read("Serving size 1 bottle" + rest)
    XCTAssertEqual(plain.servingDesc, "1 bottle")
    XCTAssertNil(plain.servingAmount)
    let none = try read("About 2.5 servings per container" + rest)
    XCTAssertEqual(none.servingsPerContainer, 2.5)
    XCTAssertEqual(none.serving(of: none.columns[0]).desc, "1 serving")
  }

  // MARK: Not a label

  func testOtherTextIsNoLabel() {
    XCTAssertNil(LabelReader.read([]))
    XCTAssertNil(LabelReader.read(lines("Ingredients: sugar, palm oil (20%), salt, whey protein, fat reduced cocoa 7.4%")))
    XCTAssertNil(LabelReader.read(lines("Grilled salmon 24\nCaesar salad 14\nKeep refrigerated")))
    XCTAssertNil(LabelReader.read(lines("Total Fat\nSodium\nProtein\nCalories")))
  }

  func testOddInputDoesNotCrash() throws {
    for text in ["Calories 99999999999999999999999", "Total Fat .", "Protein ,,,", "Sodium 1.2.3.4mg", "Fat 🍕g", "%", "Serving size", "Serving size ()"] {
      _ = LabelReader.read(lines(text + "\nTotal Fat 8g\nProtein 3g\nTotal Carbohydrate 30g"))
    }
    XCTAssertNil(try values("Calories 99999999\nTotal Fat 8g\nProtein 3g\nSodium 5mg")[.calories])
  }

  func testNutrientsFromValues() {
    let n = usNewValues.nutrients
    XCTAssertEqual([n.kcal, n.proteinG, n.carbsG, n.fatG, n.satFatG, n.sodiumMg, n.fiberG, n.sugarG], [230, 3, 37, 8, 1, 160, 4, 12])
    XCTAssertEqual(n.potassiumMg, 235)
    XCTAssertNil(n.phosphorusMg)
  }
}
