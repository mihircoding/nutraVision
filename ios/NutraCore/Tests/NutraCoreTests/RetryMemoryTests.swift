import XCTest
@testable import NutraCore

final class RetryMemoryTests: XCTestCase {
    private struct Drink: RetryableEntry {
        var id = UUID()
        var at: Date
        var ml: Double
        var entryDate: Date? { get { at } set { if let newValue { at = newValue } } }
    }
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testRetryKeepsTheFirstIdAndTime() {
        let memory = RetryMemory<Drink>()
        let first = memory.attempt([Drink(at: start, ml: 250)], now: start)
        XCTAssertFalse(first.isRetry)
        let later = start.addingTimeInterval(65)
        let second = memory.attempt([Drink(at: later, ml: 250)], now: later)
        XCTAssertTrue(second.isRetry)
        XCTAssertEqual(second.entries, first.entries)
    }

    func testAnEditedEntryIsNew() {
        let memory = RetryMemory<Drink>()
        _ = memory.attempt([Drink(at: start, ml: 250)], now: start)
        XCTAssertFalse(memory.attempt([Drink(at: start, ml: 500)], now: start).isRetry)
        // The time was changed by hand, not by waiting.
        _ = memory.attempt([Drink(at: start, ml: 250)], now: start)
        XCTAssertFalse(memory.attempt([Drink(at: start.addingTimeInterval(-3_600), ml: 250)], now: start).isRetry)
    }

    func testTheSameThingAgainAfterASaveOrMuchLaterIsNew() {
        let memory = RetryMemory<Drink>()
        _ = memory.attempt([Drink(at: start, ml: 250)], now: start)
        memory.succeeded()
        XCTAssertFalse(memory.attempt([Drink(at: start, ml: 250)], now: start).isRetry)
        let tomorrow = start.addingTimeInterval(86_400)
        XCTAssertFalse(memory.attempt([Drink(at: tomorrow, ml: 250)], now: tomorrow).isRetry)
    }

    func testARowKeptOnScreenIsARetryHoweverLate() {
        let memory = RetryMemory<Drink>()
        let drink = Drink(at: start, ml: 250)
        _ = memory.attempt([drink], now: start)
        XCTAssertTrue(memory.attempt([drink], now: start.addingTimeInterval(5_000)).isRetry)
    }
}
