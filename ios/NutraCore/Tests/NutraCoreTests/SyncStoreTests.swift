import XCTest
@testable import NutraCore

/// A server that, like the real one, ignores an insert of an id it has, and can lose its answer.
@MainActor
private final class FakeServer {
    var rows: [UUID: TestDrink] = [:]
    var inserts: [UUID: Int] = [:]
    /// What happens to each request in turn; "ok" when there are no more.
    enum Weather { case ok, lostBefore, lostAnswer }
    var weather: [Weather] = []

    func take(_ batch: [PendingChange]) -> ServerAnswer {
        let now = weather.isEmpty ? .ok : weather.removeFirst()
        if now == .lostBefore { return .noConnection }
        for change in batch {
            let row = change.payload.flatMap { try? JSONDecoder().decode(TestDrink.self, from: $0) }
            if let row, row.ml > 5_000 { return .refused("too much") }
            switch change.action {
            case .insert:
                if rows[change.rowId] != nil, change.replacesStored {
                    rows[change.rowId] = row
                } else if rows[change.rowId] == nil, let row {
                    rows[change.rowId] = row
                    inserts[change.rowId, default: 0] += 1
                }
            case .update: if rows[change.rowId] != nil { rows[change.rowId] = row }
            case .delete: rows[change.rowId] = nil
            }
        }
        return now == .lostAnswer ? .noConnection : .stored
    }
}

@MainActor
final class SyncStoreTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent("SyncStoreTests-\(UUID().uuidString)")
    private let account = UUID()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    override func tearDown() async throws { try? FileManager.default.removeItem(at: root) }

    private func open(_ user: UUID? = nil) throws -> SyncStore {
        try SyncStore(folder: AccountFolder(root: root, userId: user ?? account))
    }

    private func add(_ drink: TestDrink, to store: SyncStore) throws {
        let payload = try SyncQueue.encode(drink)
        try store.edit { $0.insert(.fluids, rowId: drink.id, payload: payload, title: "Drink") }
    }

    func testEntriesSurviveARestart() async throws {
        let drink = TestDrink(at: start, ml: 250)
        try add(drink, to: open())
        let server = FakeServer()
        let again = try open()
        let end = await again.send(server.take)
        XCTAssertEqual(end, .done)
        XCTAssertEqual(server.rows, [drink.id: drink])
        XCTAssertTrue(try open().queue.isEmpty)
    }

    /// The app is closed at every possible moment: the store is thrown away and opened again from disk.
    func testClosedAtAnyMomentEachEntryArrivesOnce() async throws {
        for moment in 0..<8 {
            for weather in [FakeServer.Weather.ok, .lostBefore, .lostAnswer] {
                let user = UUID()
                let server = FakeServer()
                let store = try open(user)
                let drinks = (0..<3).map { TestDrink(at: start.addingTimeInterval(Double($0)), ml: 100) }
                for drink in drinks { try add(drink, to: store) }
                var changed = drinks[1]
                changed.ml = 300
                let edited = try SyncQueue.encode(changed)
                var step = 0
                _ = await store.send { batch in
                    step += 1
                    if step * 2 - 1 == moment { return .noConnection }  // closed before the request left
                    server.weather = [weather]
                    let answer = server.take(batch)
                    if step * 2 == moment { return .noConnection }  // closed before the answer was stored
                    if step == 2 { _ = try? store.edit { $0.update(.fluids, rowId: changed.id, payload: edited, title: "") } }
                    return answer
                }
                let reopened = try open(user)
                if reopened.queue.changes.contains(where: { $0.rowId == changed.id }) || server.rows[changed.id]?.ml != 300 {
                    try reopened.edit { $0.update(.fluids, rowId: changed.id, payload: edited, title: "") }
                }
                try reopened.edit { _ = $0.delete(.fluids, rowId: drinks[2].id, title: "") }
                server.weather = []
                let end = await reopened.send(server.take)
                XCTAssertEqual(end, .done)
                XCTAssertEqual(server.rows, [drinks[0].id: drinks[0], changed.id: changed], "moment \(moment), \(weather)")
                XCTAssertTrue(server.inserts.values.allSatisfy { $0 == 1 })
                XCTAssertTrue(reopened.queue.isEmpty)
            }
        }
    }

    func testRandomDaysOnABadConnection() async throws {
        var random = SystemRandomNumberGenerator()
        for _ in 0..<60 {
            let user = UUID()
            let server = FakeServer()
            var store = try open(user)
            var expected: [UUID: TestDrink] = [:]
            for _ in 0..<25 {
                switch Int.random(in: 0..<6, using: &random) {
                case 0, 1:
                    let drink = TestDrink(at: start, ml: Double(Int.random(in: 1...900)))
                    expected[drink.id] = drink
                    try add(drink, to: store)
                case 2:
                    guard var drink = expected.values.randomElement() else { continue }
                    drink.ml = Double(Int.random(in: 1...900))
                    expected[drink.id] = drink
                    let payload = try SyncQueue.encode(drink)
                    try store.edit { $0.update(.fluids, rowId: drink.id, payload: payload, title: "") }
                case 3:
                    guard let id = expected.keys.randomElement() else { continue }
                    expected[id] = nil
                    try store.edit { _ = $0.delete(.fluids, rowId: id, title: "") }
                case 4:
                    server.weather = (0..<3).map { _ in [.ok, .lostBefore, .lostAnswer].randomElement()! }
                    _ = await store.send(server.take)
                default: store = try open(user)
                }
                let shown = store.queue.overlay(Array(server.rows.values), .fluids, from: start, to: start.addingTimeInterval(1))
                XCTAssertEqual(Dictionary(uniqueKeysWithValues: shown.map { ($0.id, $0) }), expected, "the screen must always show what was done")
            }
            server.weather = []
            _ = await store.send(server.take)
            XCTAssertEqual(server.rows, expected)
            XCTAssertTrue(server.inserts.values.allSatisfy { $0 == 1 })
        }
    }

    func testARefusedEntryDoesNotStopTheRest() async throws {
        let store = try open()
        let bad = TestDrink(at: start, ml: 9_999), good = TestDrink(at: start, ml: 250)
        try add(bad, to: store)
        try add(good, to: store)
        let server = FakeServer()
        let end = await store.send(server.take)
        XCTAssertEqual(end, .done)
        XCTAssertEqual(server.rows, [good.id: good])
        XCTAssertEqual(try open().queue.failed.map(\.failure), ["too much"])
    }

    func testAnotherAccountNeverSeesOrSendsIt() async throws {
        let first = try open()
        try add(TestDrink(at: start, ml: 250), to: first)
        let second = UUID()
        XCTAssertTrue(try open(second).queue.isEmpty)
        AccountFolder.eraseAll(in: root, except: second)
        XCTAssertFalse(AccountFolder(root: root, userId: account).exists)
        XCTAssertTrue(AccountFolder(root: root, userId: second).exists)
    }

    func testSigningOutWhileSendingLeavesNothingBehind() async throws {
        let store = try open()
        try add(TestDrink(at: start, ml: 250), to: store)
        try add(TestDrink(at: start, ml: 500), to: store)
        var requests = 0
        let end = await store.send { _ in
            requests += 1
            store.close()
            return .stored
        }
        XCTAssertEqual(end, .stopped)
        XCTAssertEqual(requests, 1, "the rest must not be sent with the next person's session")
        XCTAssertFalse(store.folder.exists)
        XCTAssertThrowsError(try add(TestDrink(at: start, ml: 1), to: store))
        XCTAssertFalse(store.folder.exists)
    }

    func testASessionTheServerEndedKeepsOnlyWhatWasNeverSent() throws {
        let store = try open()
        let drink = TestDrink(at: start, ml: 250)
        try add(drink, to: store)
        try store.folder.write(Data("{}".utf8), "profile.json")
        store.suspend()
        AccountFolder.keepUnsent(in: root)
        XCTAssertThrowsError(try add(TestDrink(at: start, ml: 1), to: store))
        XCTAssertNil(try store.folder.read("profile.json"))
        XCTAssertEqual(try open().queue.changes.map(\.rowId), [drink.id])

        AccountFolder.keepUnsent(in: root, now: Date().addingTimeInterval(31 * 86_400))
        XCTAssertFalse(store.folder.exists, "not for ever")
        let empty = try open()
        empty.suspend()
        XCTAssertFalse(empty.folder.exists, "nothing to keep")
    }

    /// The entry reached the server, and the connection went before the diary could be fetched again.
    func testAConfirmedEntryStaysInTheCopy() async throws {
        let store = try open()
        var saved = SavedRows<TestDrink>()
        saved.replaceAll([], from: start)
        store.onStored = { saved.add($0, .fluids) }
        var drink = TestDrink(at: start, ml: 250)
        try add(drink, to: store)
        let server = FakeServer()
        _ = await store.send(server.take)
        XCTAssertTrue(store.queue.isEmpty)
        func shown() -> [TestDrink] {
            store.queue.overlay(saved.rows(from: start, to: start.addingTimeInterval(1)) ?? [], .fluids, from: start, to: start.addingTimeInterval(1))
        }
        XCTAssertEqual(shown(), [drink])
        drink.ml = 300
        let payload = try SyncQueue.encode(drink)
        try store.edit { $0.update(.fluids, rowId: drink.id, payload: payload, title: "") }
        _ = await store.send(server.take)
        XCTAssertEqual(shown(), [drink])
        try store.edit { _ = $0.delete(.fluids, rowId: drink.id, title: "") }
        _ = await store.send(server.take)
        XCTAssertEqual(shown(), [])
    }

    func testAChangeThatCantBeStoredIsReported() throws {
        let store = try open()
        try FileManager.default.removeItem(at: store.folder.url)
        XCTAssertThrowsError(try add(TestDrink(at: start, ml: 250), to: store))
        XCTAssertTrue(store.queue.isEmpty)
    }

    /// Stored with the answer lost, then refused for another reason: the entry is on the server although it says "couldn't be saved".
    func testDeletingARefusedEntryThatHadArrivedDeletesItThereToo() async throws {
        let store = try open()
        let server = FakeServer()
        let drink = TestDrink(at: start, ml: 250)
        try await arriveThenFail(drink, store, server)
        try store.edit { _ = $0.delete(.fluids, rowId: drink.id, title: "") }
        _ = await store.send(server.take)
        XCTAssertTrue(server.rows.isEmpty, "it would come back in the diary")
    }

    func testFixingARefusedEntryThatHadArrivedChangesItThereToo() async throws {
        let store = try open()
        let server = FakeServer()
        var drink = TestDrink(at: start, ml: 250)
        try await arriveThenFail(drink, store, server)
        drink.ml = 300
        let payload = try SyncQueue.encode(drink)
        try store.edit { $0.update(.fluids, rowId: drink.id, payload: payload, title: "") }
        _ = await store.send(server.take)
        XCTAssertEqual(server.rows, [drink.id: drink])
        XCTAssertTrue(store.queue.isEmpty)
    }

    private func arriveThenFail(_ drink: TestDrink, _ store: SyncStore, _ server: FakeServer) async throws {
        try add(drink, to: store)
        server.weather = [.lostAnswer]
        _ = await store.send(server.take)
        for _ in 0..<5 { _ = await store.send { _ in .trouble("odd") } }
        XCTAssertEqual(store.queue.failed.count, 1)
    }

    func testAFileThatMakesNoSenseIsReported() throws {
        let store = try open()
        try add(TestDrink(at: start, ml: 250), to: store)
        try store.folder.write(Data("not json".utf8), "waiting.json")
        XCTAssertEqual(try open().queue.unreadable, 1, "the person must hear that something is missing")
    }

    func testOnlyOneRunAtATime() async throws {
        let store = try open()
        try add(TestDrink(at: start, ml: 250), to: store)
        var inner: SyncStore.End?
        _ = await store.send { _ in
            inner = await store.send { _ in XCTFail("sent twice"); return .stored }
            return .stored
        }
        XCTAssertEqual(inner, .stopped)
    }

    // MARK: What is kept to look at

    func testSavedRowsOnlyAnswerForDaysTheyHave() {
        var saved = SavedRows<TestDrink>()
        let day: TimeInterval = 86_400
        XCTAssertNil(saved.rows(from: start, to: start.addingTimeInterval(day)))
        saved.replace([TestDrink(at: start, ml: 1)], from: start, to: start.addingTimeInterval(day))
        XCTAssertNil(saved.rows(from: start, to: start.addingTimeInterval(day)), "one day doesn't make a history")
        let old = TestDrink(at: start, ml: 1), new = TestDrink(at: start.addingTimeInterval(day), ml: 2)
        saved.replaceAll([old, new], from: start)
        XCTAssertNil(saved.rows(from: start.addingTimeInterval(-1), to: start.addingTimeInterval(day)))
        XCTAssertEqual(saved.rows(from: start, to: start.addingTimeInterval(day)), [old])
        XCTAssertEqual(saved.rows(from: start.addingTimeInterval(5 * day), to: start.addingTimeInterval(6 * day)), [], "a new day")
        // Moved to the next day on the server.
        var moved = old
        moved.at = new.at
        saved.replace([moved, new], from: new.at, to: new.at.addingTimeInterval(day))
        XCTAssertEqual(saved.rows.count, 2)
        saved.replace([], from: start, to: start.addingTimeInterval(day))
        XCTAssertEqual(saved.rows.count, 2)
    }

    func testRecentResultsAreBounded() throws {
        var recent = RecentResults<Int>(limit: 2)
        recent.save(1, for: "Greek  Yogurt")
        recent.save(2, for: "oats")
        recent.save(3, for: "greek yogurt ")
        recent.save(4, for: "tea")
        XCTAssertEqual(recent.count, 2)
        XCTAssertEqual(recent["GREEK YOGURT"], 3)
        XCTAssertNil(recent["oats"])
        XCTAssertEqual(recent.values, [4, 3])
        let read = try JSONDecoder().decode(RecentResults<Int>.self, from: JSONEncoder().encode(recent))
        XCTAssertEqual(read["tea"], 4)
    }
}
