import XCTest
@testable import NutraCore

/// The MyFitnessPal headers follow what people describe online; no real export was available to check them against.
final class ImportTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()
    private var now: Date { day(2026, 12, 30) }

    private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func read(_ text: String, unit: WeightUnit = .lb, change: (inout ImportReader) -> Void = { _ in })
        throws -> (reader: ImportReader, result: ImportReader.Result) {
        let table = try CSVTable(Data(text.utf8))
        var reader = ImportReader(guessing: table, weightUnit: unit)
        change(&reader)
        return (reader, reader.read(table, now: now, calendar: calendar))
    }

    // MARK: CSV

    func testQuotesLineEndingsAndSeparators() throws {
        let rows = try CSVTable.parse("a,\"b, \"\"c\"\"\",d\r\n\"two\r\nlines\",5\" sub,\r\n\r\nlast")
        XCTAssertEqual(rows.map(\.cells), [["a", "b, \"c\"", "d"], ["two\r\nlines", "5\" sub", ""], ["last"]])
        XCTAssertEqual(rows.map(\.line), [1, 2, 5])
        XCTAssertEqual(try CSVTable.parse("a\rb\n").map(\.line), [1, 2])
        XCTAssertEqual(try CSVTable(Data("date\tkcal\n2026-01-02\t5".utf8)).rows.map(\.cells), [["2026-01-02", "5"]])
    }

    func testWhatWeExportCanBeReadBack() throws {
        let text = CSV.document(header: ["date", "food"], rows: [["2026-01-02", CSV.text("=cmd, \"x\"\r\ny")]])
        let table = try CSVTable(Data(text.utf8))
        XCTAssertEqual(table.cell(1, in: table.rows[0]), "=cmd, \"x\"\r\ny")
        XCTAssertEqual(table.cell(9, in: table.rows[0]), "")
    }

    func testEncodingsAndFilesThatArentText() throws {
        let text = "Date,Weight\n2026-01-02,80\n"
        XCTAssertEqual(try CSVTable(Data([0xEF, 0xBB, 0xBF]) + Data(text.utf8)).header, ["Date", "Weight"])
        XCTAssertEqual(try CSVTable(Data([0xFF, 0xFE]) + text.data(using: .utf16LittleEndian)!).header, ["Date", "Weight"])
        let latin = try CSVTable(Data("date;kcal;food\n2026-01-02;5;".utf8) + Data([0x43, 0x72, 0xE8, 0x6D, 0x65]))
        XCTAssertEqual(latin.rows[0].cells[2], "Crème")
        XCTAssertThrowsError(try CSVTable(Data([0x50, 0x4B, 3, 4, 0, 0]))) { XCTAssertEqual($0 as? CSVTable.Problem, .notText) }
        XCTAssertThrowsError(try CSVTable(Data())) { XCTAssertEqual($0 as? CSVTable.Problem, .empty) }
        XCTAssertThrowsError(try CSVTable(Data("Date,Weight\n".utf8))) { XCTAssertEqual($0 as? CSVTable.Problem, .empty) }
    }

    func testLimits() throws {
        XCTAssertThrowsError(try CSVTable(Data(count: CSVTable.maxBytes + 1))) { XCTAssertEqual($0 as? CSVTable.Problem, .tooLarge) }
        let line = "2026-01-02,Lunch,500,20,1,1,1,1,300,200,40,5,6,30,1,1,1,1,\n"
        let header = "Date,Meal,Calories,Fat (g),Saturated Fat,Polyunsaturated Fat,Monounsaturated Fat,Trans Fat,Cholesterol,Sodium (mg),Potassium,Carbohydrates (g),Fiber,Sugar,Protein (g),Vitamin A,Vitamin C,Calcium,Iron,Note\n"
        XCTAssertThrowsError(try CSVTable(Data((header + String(repeating: line, count: 20_001)).utf8))) {
            XCTAssertEqual($0 as? CSVTable.Problem, .tooManyRows)
        }
        let (_, result) = try read(header + String(repeating: line, count: 20_000))
        XCTAssertEqual(result.foods.count, 20_000)
    }

    // MARK: MyFitnessPal

    func testMyFitnessPalNutrition() throws {
        let (reader, result) = try read("""
        Date,Meal,Calories,Fat (g),Saturated Fat,Polyunsaturated Fat,Monounsaturated Fat,Trans Fat,Cholesterol,Sodium (mg),Potassium,Carbohydrates (g),Fiber,Sugar,Protein (g),Vitamin A,Vitamin C,Calcium,Iron,Note
        2026-01-02,Breakfast,"1,250.5",12.5,3.1,0,0,0,0,420,310,55.2,6,12,20.1,0,0,0,0,
        2026-01-02,Snacks,120,1,0,0,0,0,0,10,0,25,3,20,1,0,0,0,0,
        2026-01-03,Pre-workout,90,0,0,0,0,0,0,5,0,20,0,18,1,0,0,0,0,
        2026-01-04,Lunch,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
        """)
        XCTAssertEqual(reader.kind, .food)
        XCTAssertEqual(result.foods.map(\.meal), [.breakfast, .snack, .snack])
        XCTAssertEqual(result.foods.map(\.name), ["Imported breakfast", "Imported snacks", "Imported Pre-workout"])
        XCTAssertEqual(result.foods[0].nutrients, Nutrients(kcal: 1_250.5, proteinG: 20.1, carbsG: 55.2, fatG: 12.5, satFatG: 3.1,
                                                            sodiumMg: 420, fiberG: 6, sugarG: 12, potassiumMg: 310))
        XCTAssertEqual(result.foods[0].at, day(2026, 1, 2))
        XCTAssertEqual(result.skipped, ["Nothing was eaten": [5]])
    }

    func testMyFitnessPalMeasurements() throws {
        let (reader, result) = try read("Date,Body Fat %,Waist,Weight\n2026-01-02,20,34,180.5\n2026-01-09,,35,\n2026-01-10,,,5\n")
        XCTAssertEqual(reader.kind, .weight)
        XCTAssertEqual(result.weights.count, 1)
        XCTAssertEqual(result.weights[0].kg, 81.87, accuracy: 0.01)
        XCTAssertEqual(result.skipped, ["No weight on that day": [3], "The weight isn't possible": [4]])
    }

    func testMyFitnessPalExercise() throws {
        let (reader, result) = try read("""
        Date,Exercise,Type,Exercise Calories,Exercise Minutes,Sets,Reps Per Set,Pounds,Steps,Note
        2026-01-02,"Running (jogging), 8 kph",Cardio,300,30,,,,,
        2026-01-02,MyFitnessPal iPhone calorie adjustment,Cardio,-85,0,,,,4000,
        2026-01-03,Bench Press,Strength,,,3,10,135,,
        2026-01-04,Weight training,Cardio,150,45,,,,,Felt strong
        """)
        XCTAssertEqual(reader.kind, .exercise)
        XCTAssertEqual(result.workouts, [
            ImportedWorkout(at: day(2026, 1, 2), kind: .running, minutes: 30, kcal: 300, notes: "Running (jogging), 8 kph"),
            ImportedWorkout(at: day(2026, 1, 4), kind: .strength, minutes: 45, kcal: 150, notes: "Weight training. Felt strong"),
        ])
        XCTAssertEqual(result.skippedCount, 2)
    }

    // MARK: Any other CSV

    func testEuropeanSpreadsheet() throws {
        let (reader, result) = try read("""
        My food diary
        Datum;Food;kJ;Protein [g];Carbs;Sodium (g)
        31.12.2025 08:15;Hafer;1.673,6;12,5;60,0;0,4
        """) { $0.columns[.kcal] = 2 }
        XCTAssertEqual(reader.dateOrder, .dayFirst)
        XCTAssertEqual(result.foods.count, 1)
        let food = try XCTUnwrap(result.foods.first)
        XCTAssertEqual(food.at, day(2025, 12, 31, 8, 15))
        XCTAssertEqual(food.meal, .breakfast)
        XCTAssertEqual(food.nutrients.proteinG, 12.5)
        XCTAssertEqual(food.nutrients.sodiumMg, 400, accuracy: 0.001)
    }

    func testEnergyInKilojoules() throws {
        let (_, result) = try read("date,name,Energy (kJ)\n2026-01-02,Oats,418.4\n")
        XCTAssertEqual(try XCTUnwrap(result.foods.first).nutrients.kcal, 100, accuracy: 0.001)
    }

    func testDateOrderIsFoundOrAsked() throws {
        XCTAssertEqual(DateOrder.detect(["03/04/2026", "25/12/2025"]), .dayFirst)
        XCTAssertEqual(DateOrder.detect(["03/04/2026", "12/25/2025 8:00 PM"]), .monthFirst)
        XCTAssertNil(DateOrder.detect(["03/04/2026", "2026-12-25"]))
        let table = try CSVTable(Data("date,weight (kg)\n03/04/2026,80\n".utf8))
        var reader = ImportReader(guessing: table, weightUnit: .lb)
        XCTAssertTrue(reader.datesAreAmbiguous(in: table))
        XCTAssertFalse(reader.needsWeightUnit(in: table))
        reader.dateOrder = .dayFirst
        XCTAssertEqual(reader.read(table, now: now, calendar: calendar).weights, [ImportedWeight(at: day(2026, 4, 3), kg: 80)])
        reader.dateOrder = .monthFirst
        XCTAssertEqual(reader.read(table, now: now, calendar: calendar).weights.map(\.at), [day(2026, 3, 4)])
    }

    func testDates() {
        func parse(_ text: String, _ time: String = "") -> Date? {
            ImportDate.parse(text, time: time, order: .monthFirst, calendar: calendar)?.date
        }
        XCTAssertEqual(parse("2026-01-02"), day(2026, 1, 2))
        XCTAssertEqual(parse("1/2/26", "9:05 PM"), day(2026, 1, 2, 21, 5))
        XCTAssertEqual(parse("Jan 2, 2026 at 12:30 AM"), day(2026, 1, 2, 0, 30))
        XCTAssertEqual(parse("2 January 2026"), day(2026, 1, 2))
        XCTAssertEqual(parse("2026-01-02T08:00:00"), day(2026, 1, 2, 8))
        XCTAssertEqual(parse("2026-01-02T13:00:00Z"), day(2026, 1, 2, 8))
        for bad in ["", "2026-02-31", "13/13/2026", "yesterday", "0/1/2026", "2026"] { XCTAssertNil(parse(bad), bad) }
    }

    func testImpossibleAndFutureRowsAreLeftOut() throws {
        let (_, result) = try read("date,food,kcal,protein\n2027-05-01,A,1,1\n1999-01-01,B,1,1\n2026-01-01,C,-5,1\n2026-01-01,D,99999999,1\n2026-01-01,E,nan,1\n2026-01-01,F,5,-1\n2026-01-01,G,5,abc\n")
        XCTAssertEqual(result.count, 0)
        XCTAssertEqual(result.skippedCount, 7)
    }

    func testDurations() throws {
        let (_, result) = try read("date,activity,duration,distance (mi)\n2026-01-02,Walk,1:15:30,2\n2026-01-02,Hike,0:45,\n2026-01-02,Bike ride,20 min,0\n")
        XCTAssertEqual(result.workouts.map(\.minutes), [75.5, 45, 20])
        XCTAssertEqual(result.workouts.map(\.kind), [.walking, .walking, .cycling])
        XCTAssertEqual(try XCTUnwrap(result.workouts[0].distanceKm), 3.2187, accuracy: 0.001)
        XCTAssertNil(result.workouts[2].distanceKm)
    }

    func testOurOwnFoodExport() throws {
        let header = ["date", "time (America/New_York)", "meal", "food", "brand", "serving", "servings", "kcal", "protein_g", "carbs_g", "fat_g",
                      "sat_fat_g", "sodium_mg", "fiber_g", "sugar_g", "potassium_mg", "phosphorus_mg"]
        let (reader, result) = try read(CSV.document(header: header, rows: [
            ["2026-01-02", "08:30", "Breakfast", "Oats", "", "1 cup", "2.00", "300", "10.0", "54.0", "5.0", "1.0", "4", "8.0", "1.0", "", "200"]]))
        XCTAssertTrue(reader.missing.isEmpty)
        XCTAssertEqual(result.foods, [ImportedFood(at: day(2026, 1, 2, 8, 30), meal: .breakfast, name: "Oats", brand: nil, serving: "1 cup",
                                                   nutrients: Nutrients(kcal: 300, proteinG: 10, carbsG: 54, fatG: 5, satFatG: 1, sodiumMg: 4,
                                                                        fiberG: 8, sugarG: 1, potassiumMg: nil, phosphorusMg: 200))])
    }

    func testUnknownColumnsAreAskedFor() throws {
        let (reader, result) = try read("When,What,How much\n2026-01-02,Oats,300\n")
        XCTAssertEqual(Set(reader.missing), [.date, .kcal])
        XCTAssertEqual(result.count, 0)
        let (_, mapped) = try read("When,What,How much\n2026-01-02,Oats,300\n") { $0.columns = [.date: 0, .name: 1, .kcal: 2] }
        XCTAssertEqual(mapped.foods.map(\.name), ["Oats"])
    }

    // MARK: Duplicates

    func testEachExistingEntryMatchesOneInTheFile() {
        let coffee = ImportDuplicates.foodKey(at: now, meal: .breakfast, name: "Coffee", kcal: 5.2, calendar: calendar)
        let tea = ImportDuplicates.foodKey(at: now, meal: .breakfast, name: "tea", kcal: 1, calendar: calendar)
        XCTAssertEqual(ImportDuplicates.new([coffee, coffee, tea], existing: [coffee], key: { $0 }), [coffee, tea])
        XCTAssertEqual(ImportDuplicates.foodKey(at: now, meal: .breakfast, name: "COFFEE", kcal: 5, calendar: calendar), coffee)
        XCTAssertEqual(ImportDuplicates.new([coffee, coffee], existing: [coffee, coffee], key: { $0 }), [])
    }
}
