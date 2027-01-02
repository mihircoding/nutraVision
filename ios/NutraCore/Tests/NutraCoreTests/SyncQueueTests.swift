import XCTest
@testable import NutraCore

struct TestDrink: RetryableEntry, Codable {
    var id = UUID()
    var at: Date
    var ml: Double
    var entryDate: Date? { get { at } set { if let newValue { at = newValue } } }
}

final class SyncQueueTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private var end: Date { start.addingTimeInterval(86_400) }

    private func add(_ drink: TestDrink, to queue: inout SyncQueue, group: UUID = UUID()) throws {
        queue.insert(.fluids, rowId: drink.id, payload: try SyncQueue.encode(drink), title: "Drink", group: group)
    }

    private func edit(_ drink: TestDrink, in queue: inout SyncQueue) throws {
        queue.update(.fluids, rowId: drink.id, payload: try SyncQueue.encode(drink), title: "Drink")
    }

    private func shown(_ queue: SyncQueue, _ rows: [TestDrink] = [], askedAt: Date? = nil) -> [Double] {
        queue.overlay(rows, .fluids, from: start, to: end, askedAt: askedAt).map(\.ml)
    }

    func testOldestFirstAndSavedTogetherAreSentTogether() throws {
        var queue = SyncQueue()
        let meal = UUID()
        let drinks = (0..<4).map { TestDrink(at: start.addingTimeInterval(Double($0)), ml: Double($0 + 1)) }
        try add(drinks[0], to: &queue)
        try add(drinks[1], to: &queue, group: meal)
        try add(drinks[2], to: &queue, group: meal)
        try add(drinks[3], to: &queue)
        var sent: [[UUID]] = []
        while !queue.nextBatch().isEmpty {
            let batch = queue.nextBatch()
            sent.append(batch.map(\.rowId))
            queue.confirmed(batch.map(\.id))
        }
        XCTAssertEqual(sent, [[drinks[0].id], [drinks[1].id, drinks[2].id], [drinks[3].id]])
    }

    func testAnEditBeforeSendingChangesTheInsert() throws {
        var queue = SyncQueue()
        var drink = TestDrink(at: start, ml: 250)
        try add(drink, to: &queue)
        drink.ml = 500
        try edit(drink, in: &queue)
        XCTAssertEqual(queue.changes.map(\.action), [.insert])
        XCTAssertEqual(shown(queue), [500])
    }

    func testAnEditAfterSendingFollowsTheInsert() throws {
        var queue = SyncQueue()
        var drink = TestDrink(at: start, ml: 250)
        try add(drink, to: &queue)
        queue.willSend(queue.nextBatch().map(\.id))
        for ml in [500.0, 750] {
            drink.ml = ml
            try edit(drink, in: &queue)
        }
        // The server may have the insert, and would ignore a changed copy of it.
        XCTAssertEqual(queue.changes.map(\.action), [.insert, .update])
        XCTAssertEqual(try JSONDecoder().decode(TestDrink.self, from: XCTUnwrap(queue.changes[0].payload)).ml, 250)
        XCTAssertEqual(shown(queue), [750])
    }

    func testDeletingWhatNeverLeftThePhoneTellsTheServerNothing() throws {
        var queue = SyncQueue()
        let drink = TestDrink(at: start, ml: 250)
        try add(drink, to: &queue)
        XCTAssertNil(queue.delete(.fluids, rowId: drink.id, title: "Drink"))
        XCTAssertTrue(queue.isEmpty)
    }

    func testDeletingWhatMayHaveArrivedIsSent() throws {
        var queue = SyncQueue()
        var drink = TestDrink(at: start, ml: 250)
        try add(drink, to: &queue)
        queue.willSend(queue.nextBatch().map(\.id))
        drink.ml = 500
        try edit(drink, in: &queue)
        let first = queue.delete(.fluids, rowId: drink.id, title: "Drink")
        XCTAssertEqual(queue.delete(.fluids, rowId: drink.id, title: "Drink"), first)
        XCTAssertEqual(queue.changes.map(\.action), [.insert, .delete])
        XCTAssertNil(queue.update(.fluids, rowId: drink.id, payload: Data(), title: "Drink"), "it's already being deleted")
        XCTAssertEqual(shown(queue, [drink]), [])
    }

    func testARefusedChangeHoldsUpOnlyItsOwnRow() throws {
        var queue = SyncQueue()
        let bad = TestDrink(at: start, ml: 9_999), good = TestDrink(at: start, ml: 250)
        try add(bad, to: &queue)
        try add(good, to: &queue)
        queue.refused(queue.nextBatch().map(\.id), message: "too much")
        XCTAssertEqual(queue.failed.map(\.rowId), [bad.id])
        XCTAssertEqual(queue.nextBatch().map(\.rowId), [good.id])
    }

    func testFixingARefusedEntrySendsItAgainAlone() throws {
        var queue = SyncQueue()
        var drinks = [TestDrink(at: start, ml: 9_999), TestDrink(at: start, ml: 250)]
        let group = UUID()
        for drink in drinks { try add(drink, to: &queue, group: group) }
        let ids = queue.nextBatch().map(\.id)
        queue.willSend(ids)
        queue.refused(ids, message: "too much")
        XCTAssertEqual(queue.failed.count, 2)
        drinks[0].ml = 300
        try edit(drinks[0], in: &queue)
        XCTAssertEqual(queue.nextBatch().map(\.rowId), [drinks[0].id])
        XCTAssertEqual(queue.nextBatch().map(\.action), [.insert])
        queue.retry(rowId: drinks[1].id)
        XCTAssertEqual(queue.nextBatch().count, 1, "one bad entry must not hold back the other again")
        XCTAssertTrue(queue.failed.isEmpty)
    }

    func testAnEntryChangedWhileItWasBeingRefused() throws {
        var queue = SyncQueue()
        var drink = TestDrink(at: start, ml: 9_999)
        try add(drink, to: &queue)
        let ids = queue.nextBatch().map(\.id)
        queue.willSend(ids)
        drink.ml = 300
        try edit(drink, in: &queue)
        queue.refused(ids, message: "too much")
        XCTAssertEqual(queue.changes.map(\.action), [.insert])
        XCTAssertTrue(queue.failed.isEmpty)
        XCTAssertEqual(shown(queue), [300])

        let again = queue.nextBatch().map(\.id)
        queue.willSend(again)
        queue.delete(.fluids, rowId: drink.id, title: "Drink")
        queue.refused(again, message: "too much")
        XCTAssertTrue(queue.isEmpty, "refused and deleted: nothing is left to do")
    }

    func testAPassingProblemBecomesFinalAfterAFewTimes() throws {
        var queue = SyncQueue()
        try add(TestDrink(at: start, ml: 250), to: &queue)
        let ids = queue.nextBatch().map(\.id)
        for _ in 0..<4 { queue.trouble(ids, message: "odd") }
        XCTAssertTrue(queue.failed.isEmpty)
        queue.trouble(ids, message: "odd")
        XCTAssertEqual(queue.failed.map(\.failure), ["odd"])
    }

    func testDiscardAndWithdraw() throws {
        var queue = SyncQueue()
        let a = TestDrink(at: start, ml: 1), b = TestDrink(at: start, ml: 2)
        try add(a, to: &queue)
        try add(b, to: &queue)
        queue.discard(rowId: a.id)
        XCTAssertEqual(queue.changes.map(\.rowId), [b.id])
        queue.withdraw(queue.changes.map(\.id))
        XCTAssertEqual(queue.changes.count, 1, "only what was refused is taken back")
        queue.refused(queue.changes.map(\.id), message: "no")
        queue.withdraw(queue.changes.map(\.id))
        XCTAssertTrue(queue.isEmpty)
    }

    func testAnAnswerThatWasAlreadyOnItsWayStillShowsTheEntry() throws {
        var queue = SyncQueue()
        let drink = TestDrink(at: start, ml: 250)
        try add(drink, to: &queue)
        let asked = start
        queue.confirmed(queue.nextBatch().map(\.id), at: start.addingTimeInterval(1))
        XCTAssertEqual(shown(queue, [], askedAt: asked), [250])
        XCTAssertEqual(shown(queue, [], askedAt: start.addingTimeInterval(2)), [], "deleted elsewhere since")
        XCTAssertEqual(queue.settled([TestDrink](), .fluids, from: start, to: end, askedAt: asked).count, 1)
    }

    func testOverlayMovesRowsInAndOutOfTheDay() throws {
        var queue = SyncQueue()
        var drink = TestDrink(at: start, ml: 250)
        let other = TestDrink(at: start.addingTimeInterval(60), ml: 100)
        drink.at = end
        try edit(drink, in: &queue)
        XCTAssertEqual(shown(queue, [TestDrink(id: drink.id, at: start, ml: 250), other]), [100])
        XCTAssertEqual(queue.overlay([other], .weights, from: start, to: end), [other], "another table's rows are left alone")
    }

    func testAnUnreadableChangeDoesNotTakeTheOthersWithIt() throws {
        var queue = SyncQueue()
        try add(TestDrink(at: start, ml: 250), to: &queue)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(queue)) as? [String: Any])
        var changes = try XCTUnwrap(json["changes"] as? [[String: Any]])
        changes.append(["table": "from a newer version"])
        json["changes"] = changes
        let read = try JSONDecoder().decode(SyncQueue.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(read.changes, queue.changes)
        XCTAssertEqual(read.unreadable, 1)
    }

    func testServerAnswers() {
        XCTAssertEqual(ServerAnswer.from(code: "23514", message: "m"), .refused("m"))
        XCTAssertEqual(ServerAnswer.from(code: "22003", message: "m"), .refused("m"))
        XCTAssertEqual(ServerAnswer.from(code: "57014", message: "m"), .noConnection)
        XCTAssertEqual(ServerAnswer.from(code: "PGRST301", message: "JWT expired"), .signInNeeded)
        // Sent without a session, because it couldn't be renewed: the entry itself is fine.
        XCTAssertEqual(ServerAnswer.from(code: "42501", message: "permission denied for table food_logs"), .signInNeeded)
        let rls = "new row violates row-level security policy for table \"food_logs\""
        XCTAssertEqual(ServerAnswer.from(code: "42501", message: rls), .refused(rls))
        XCTAssertEqual(ServerAnswer.from(code: nil, message: "m"), .trouble("m"))
    }
}
