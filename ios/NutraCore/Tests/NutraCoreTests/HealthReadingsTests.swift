import XCTest
@testable import NutraCore

final class HealthReadingsTests: XCTestCase {
  private let start = Date(timeIntervalSince1970: 1_800_000_000)  // on the hour
  private var day: DateInterval { DateInterval(start: start, duration: 86_400) }

  private func sugar(_ id: String, _ minutes: Double, _ mgDl: Double, source: String = "meter") -> HealthReading {
    HealthReading(id: id, source: source, at: start.addingTimeInterval(minutes * 60), value: .glucose(mgDl: mgDl))
  }
  private func pressure(_ id: String, _ minutes: Double, _ s: Int, _ d: Int, source: String = "cuff") -> HealthReading {
    HealthReading(id: id, source: source, at: start.addingTimeInterval(minutes * 60), value: .bloodPressure(systolic: s, diastolic: d))
  }
  private func stored(_ readings: [HealthReading]) -> [StoredReading] {
    readings.map { StoredReading(healthId: $0.id, at: $0.at, value: $0.value) }
  }
  /// The account after a plan.
  private func apply(_ plan: ReadingImport.Plan, to rows: [StoredReading]) -> [StoredReading] {
    rows.filter { row in !(row.healthId.map(plan.remove.contains) ?? false) } + stored(plan.add)
  }

  func testImportingAgainAddsNothing() {
    let health = [pressure("a", 0, 128, 82), pressure("b", 3, 126, 80), sugar("c", 5, 110)]
    let first = ReadingImport.plan(health: health, stored: [], in: day)
    XCTAssertEqual(first.add.map(\.id), ["a", "b", "c"])
    XCTAssertEqual(ReadingImport.plan(health: health, stored: stored(first.add), in: day), .init())
  }

  func testAReadingWrittenTwiceComesInOnce() {
    let health = [pressure("a", 10, 128, 82), pressure("b", 10.7, 128, 82, source: "other app"), pressure("c", 10.5, 130, 82),
                  sugar("d", 59.9, 126), sugar("e", 60.1, 126.1)]  // also over the edge of an hour
    let plan = ReadingImport.plan(health: health, stored: [], in: day)
    XCTAssertEqual(plan.add.map(\.id), ["a", "c", "d"])
    // The copy that is there stays, whichever it is.
    XCTAssertEqual(ReadingImport.plan(health: health, stored: stored([health[1], health[2], health[3]]), in: day), .init())
    // The stored one was deleted in Health: its copy takes over.
    let left = ReadingImport.plan(health: Array(health.dropFirst()), stored: [], in: day)
    XCTAssertEqual(left.add.map(\.id), ["c", "b", "d"])
  }

  func testACopyBeforeTheRangeCounts() {
    let hour = DateInterval(start: start.addingTimeInterval(3600), duration: 3600)
    let health = [sugar("d", 59.9, 126), sugar("e", 60.1, 126)]
    XCTAssertEqual(ReadingImport.plan(health: health, stored: stored([health[0]]), in: hour), .init())
  }

  func testANewPhoneWithOtherIdsReplacesInsteadOfAddingCopies() {
    let plan = ReadingImport.plan(health: [pressure("new", 0, 128, 82)], stored: stored([pressure("old", 0, 128, 82)]), in: day)
    XCTAssertEqual(plan.add.map(\.id), ["new"])
    XCTAssertEqual(plan.remove, ["old"])
    // A reading that only the other phone has stays.
    XCTAssertEqual(ReadingImport.plan(health: [], stored: stored([pressure("old", 0, 128, 82)]), in: day), .init())
  }

  func testTypedFromTheCuffIsNotAddedAgain() {
    let typed = StoredReading(healthId: nil, at: start.addingTimeInterval(600), value: .bloodPressure(systolic: 128, diastolic: 82))
    let plan = ReadingImport.plan(health: [pressure("a", 0, 128, 82), pressure("b", 30, 128, 82), pressure("c", 1, 131, 82)],
                                  stored: [typed], in: day)
    XCTAssertEqual(plan.add.map(\.id), ["c", "b"])
  }

  func testWhatThePersonDeletedStaysAway() {
    let health = [pressure("a", 0, 128, 82), pressure("copy", 0.5, 128, 82), pressure("b", 5, 120, 80)]
    XCTAssertEqual(ReadingImport.plan(health: health, stored: [], dropped: ["a"], in: day).add.map(\.id), ["b"])
    // Still in the account because the deletion hasn't synced: left to the queue.
    XCTAssertEqual(ReadingImport.plan(health: health, stored: stored([health[0], health[2]]), dropped: ["a"], in: day), .init())
  }

  func testMeterReadingsAreAllKept() {
    let treatedLow = [sugar("a", 0, 52), sugar("b", 15, 66), sugar("c", 30, 92)]
    XCTAssertEqual(ReadingImport.plan(health: treatedLow, stored: [], in: day).add.count, 3)
  }

  func testASensorKeepsTheLastOfEachHourAndItsExtremes() {
    /// Every five minutes for an hour, rising by 2.
    func hour(_ name: String, from minute: Double, base: Double, except: [Int: Double] = [:]) -> [HealthReading] {
      (0..<12).map { (i: Int) -> HealthReading in
        let mgDl: Double = except[i] ?? base + Double(i) * 2
        return sugar("\(name)\(i)", minute + Double(i) * 5, mgDl)
      }
    }
    let calm = hour("calm", from: 0, base: 100)
    let low = hour("low", from: 60, base: 95, except: [4: 51, 5: 60])
    let high = hour("high", from: 120, base: 200, except: [3: 290])
    let meter = sugar("finger", 20, 104, source: "other meter")
    let plan = ReadingImport.plan(health: calm + low + high + [meter], stored: [], in: day)
    XCTAssertEqual(plan.add.map(\.id), ["finger", "calm11", "low4", "low11", "high3", "high11"])
  }

  func testASensorGivesTheSameResultInAnyPieces() {
    var all: [HealthReading] = []
    for i in 0..<(5 * 12) { all.append(sugar(String(format: "s%03d", i), Double(i) * 5, 60 + Double((i * 37) % 220), source: "sensor")) }
    let atOnce = ReadingImport.plan(health: all, stored: [], in: day).add.map(\.id).sorted()
    var rows: [StoredReading] = []
    for step in stride(from: 1, through: all.count, by: 7) + [all.count] {
      rows = apply(ReadingImport.plan(health: Array(all.prefix(step)), stored: rows, in: day), to: rows)
    }
    XCTAssertEqual(rows.compactMap(\.healthId).sorted(), atOnce)
    XCTAssertLessThanOrEqual(atOnce.count, 5 * 3)
  }

  func testADeletedLowGivesWayToTheNextLowest() {
    let hour = (0..<12).map { (i: Int) -> HealthReading in
      let mgDl: Double = i == 4 ? 51 : i == 7 ? 62 : 90 + Double(i) * 3
      return sugar("s\(i)", Double(i) * 5, mgDl)
    }
    let first = ReadingImport.plan(health: hour, stored: [], in: day)
    XCTAssertEqual(first.add.map(\.id), ["s4", "s11"])
    let rows = stored(first.add).filter { $0.healthId != "s4" }
    XCTAssertEqual(ReadingImport.plan(health: hour.filter { $0.id != "s4" }, stored: rows, in: day).add.map(\.id), ["s7"])
  }

  func testRangesAreWholeHoursAndNearbyOnesTogether() {
    let ranges = ReadingImport.ranges(around: [start.addingTimeInterval(20 * 86_400), start.addingTimeInterval(90), start.addingTimeInterval(7300)])
    XCTAssertEqual(ranges, [DateInterval(start: start, duration: 3 * 3600),
                            DateInterval(start: start.addingTimeInterval(20 * 86_400), duration: 3600)])
  }

  func testNumbersThatCantBeStored() {
    XCTAssertNil(ReadingImport.bloodPressure(systolic: 20, diastolic: 10))
    XCTAssertNil(ReadingImport.bloodPressure(systolic: 80, diastolic: 130))
    XCTAssertEqual(ReadingImport.bloodPressure(systolic: 127.6, diastolic: 82.2), .bloodPressure(systolic: 128, diastolic: 82))
    XCTAssertNil(ReadingImport.glucose(mgDl: 4))
    XCTAssertNil(ReadingImport.pulse(0))
    XCTAssertEqual(ReadingImport.pulse(71.6), 72)
  }

  func testMmolReadingsMatchTheOnesTypedInTheApp() {
    for tenths in 6...555 {
      let mmol = Double(tenths) / 10
      let typed = (mmol * 18 * 10).rounded() / 10
      // A few land on a whole mg/dL, where a mg/dL meter can't be told from a mmol/L one; those stay as they are.
      guard case .glucose(let mgDl)? = ReadingImport.glucose(mgDl: mmol * 18.0156) else { return XCTFail("\(mmol)") }
      XCTAssertEqual(mgDl, typed, accuracy: 0.9, "\(mmol)")
      XCTAssertEqual((mgDl / 18 * 10).rounded(), Double(tenths), "\(mmol)")
    }
    XCTAssertEqual(ReadingImport.glucose(mgDl: 180.156), .glucose(mgDl: 180))  // 10.0 mmol/L, which isn't high
    XCTAssertEqual(ReadingImport.glucose(mgDl: 181), .glucose(mgDl: 181))
    XCTAssertEqual(ReadingImport.glucose(mgDl: 70), .glucose(mgDl: 70))
  }

  func testOnlyAFreshDangerousReadingGetsAdvice() {
    func advice(_ value: HealthReading.Value, hoursAgo: Double, pregnant: Bool = false) -> Bool {
      ReadingFreshness.needsAdvice(value, context: nil, at: start.addingTimeInterval(-hoursAgo * 3600), pregnant: pregnant, now: start)
    }
    let crisis = HealthReading.Value.bloodPressure(systolic: 190, diastolic: 125)
    XCTAssertTrue(advice(crisis, hoursAgo: 1))
    XCTAssertFalse(advice(crisis, hoursAgo: 24 * 30))
    XCTAssertFalse(advice(crisis, hoursAgo: -5))
    XCTAssertFalse(advice(.bloodPressure(systolic: 145, diastolic: 92), hoursAgo: 1))
    XCTAssertTrue(advice(.bloodPressure(systolic: 145, diastolic: 92), hoursAgo: 1, pregnant: true))
    XCTAssertTrue(advice(.glucose(mgDl: 50), hoursAgo: 0.1))
    XCTAssertTrue(advice(.glucose(mgDl: 320), hoursAgo: 2))
    XCTAssertFalse(advice(.glucose(mgDl: 50), hoursAgo: 5))
    XCTAssertFalse(advice(.glucose(mgDl: 120), hoursAgo: 0))
  }

  func testReadingsWaitInTheSameQueue() throws {
    var queue = SyncQueue()
    let drink = TestDrink(at: start, ml: 1)
    queue.insert(.vitals, rowId: drink.id, payload: try SyncQueue.encode(drink), title: "Blood pressure, 128/82")
    queue.insert(.symptoms, rowId: UUID(), payload: Data("{}".utf8), title: "Symptoms, 4 of 10")
    let again = try JSONDecoder().decode(SyncQueue.self, from: JSONEncoder().encode(queue))
    XCTAssertEqual(again.changes.map(\.table.rawValue), ["vital_logs", "symptom_logs"])
    XCTAssertEqual(again.overlay([TestDrink](), .vitals, from: start, to: start.addingTimeInterval(1)).map(\.id), [drink.id])
  }
}
