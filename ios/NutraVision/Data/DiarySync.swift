import Foundation
import Network
import NutraCore
import Observation
import Supabase

/// A signed-in patient's diary on this iPhone: the last known profile and recent days to look at without a connection,
/// and the changes that the server hasn't confirmed yet. Every save goes through the queue on disk first, so it isn't
/// lost when the connection or the app goes. Only opened for patients: what doctors see is never stored.
@Observable
@MainActor
final class DiarySync {
    static let shared = DiarySync()

    /// Not confirmed by the server yet, oldest first.
    private(set) var changes: [PendingChange] = []
    /// The last request got an answer.
    private(set) var isConnected = true
    private(set) var isSending = false
    /// The iPhone itself says there is no network, so there's no point in waiting for an answer.
    var hasNoNetwork: Bool { !hasPath }
    /// What the server said when it couldn't take a change for now.
    private(set) var problem: String?

    var waiting: [PendingChange] { changes.filter { $0.failure == nil } }
    var failed: [PendingChange] { changes.filter { $0.failure != nil } }

    /// Set by `AppModel`.
    @ObservationIgnored var onSynced: (() async -> Void)?
    @ObservationIgnored var onReconnect: (() async -> Void)?

    @ObservationIgnored private var userId: UUID?
    @ObservationIgnored private var store: SyncStore?
    @ObservationIgnored private var saved = SavedDiary()
    @ObservationIgnored private var hasPath = true
    @ObservationIgnored private var retryDelay: TimeInterval = 30
    @ObservationIgnored private var retry: Task<Void, Never>?
    @ObservationIgnored private var refreshedAt = Date.distantPast
    @ObservationIgnored private let monitor = NWPathMonitor()

    private static var root: URL { URL.applicationSupportDirectory.appendingPathComponent("Offline", isDirectory: true) }

    private init() {
        monitor.pathUpdateHandler = { path in
            let available = path.status != .unsatisfied
            Task { @MainActor in DiarySync.shared.pathChanged(available) }
        }
        monitor.start(queue: DispatchQueue(label: "com.nutravision.network"))
    }

    private func pathChanged(_ available: Bool) {
        let cameBack = available && (!hasPath || !isConnected)
        hasPath = available
        if !available { isConnected = false }
        if cameBack, store != nil { Task { await onReconnect?() } }
    }

    // MARK: The account

    /// Opens what is stored for the person who is signed in, and removes what belongs to anyone else.
    /// Returns false when changes that were waiting couldn't be read.
    @discardableResult
    func resume(userId: UUID) -> Bool {
        if self.userId == userId { return true }
        store?.close()
        reset()
        AccountFolder.eraseAll(in: Self.root, except: userId)
        guard AccountFolder(root: Self.root, userId: userId).exists else { return true }
        open(userId)
        return (store?.queue.unreadable ?? 0) == 0
    }

    /// Starts keeping a copy, once the server has said that this is a patient.
    func start(with profile: ProfileRow) {
        guard profile.role == .patient else { return close() }
        resume(userId: profile.id)
        if store == nil { open(profile.id) }
        keep(profile)
    }

    private func open(_ id: UUID) {
        // Fails on a locked phone. Then the app works as it does without a copy, and the next refresh tries again.
        guard let store = try? SyncStore(folder: AccountFolder(root: Self.root, userId: id)) else { return }
        self.store = store
        userId = id
        saved = SavedDiary()
        saved.profile = try? store.folder.read(Self.profileFile)
        saved.food = load(SyncTable.food.rawValue) ?? SavedRows()
        saved.fluids = load(SyncTable.fluids.rawValue) ?? SavedRows()
        saved.weights = load(SyncTable.weights.rawValue) ?? SavedRows()
        saved.workouts = load(SyncTable.workouts.rawValue) ?? SavedRows()
        saved.vitals = load(SyncTable.vitals.rawValue) ?? SavedRows()
        saved.symptoms = load(SyncTable.symptoms.rawValue) ?? SavedRows()
        saved.results = load(Self.resultsFile) ?? FoodResults()
        store.onChange = { [weak self, weak store] in
            guard let self, let store, store === self.store else { return }
            self.changes = store.queue.changes
        }
        store.onStored = { [weak self, weak store] stored in
            guard let self, let store, store === self.store, let table = stored.first?.table else { return }
            switch table {
            case .food: self.keep(stored, in: \.food)
            case .fluids: self.keep(stored, in: \.fluids)
            case .weights: self.keep(stored, in: \.weights)
            case .workouts: self.keep(stored, in: \.workouts)
            case .vitals: self.keep(stored, in: \.vitals)
            case .symptoms: self.keep(stored, in: \.symptoms)
            }
        }
        changes = store.queue.changes
    }

    private func keep<Row: DiaryRow>(_ stored: [PendingChange], in rows: WritableKeyPath<SavedDiary, SavedRows<Row>>) {
        saved[keyPath: rows].add(stored, Row.syncTable)
        write(saved[keyPath: rows], Row.syncTable.rawValue)
    }

    /// Foods that went to the server without the queue.
    func keep(_ foods: [FoodLogRow]) {
        guard !foods.isEmpty, foods[0].userId == userId else { return }
        saved.food.replace(foods, from: .distantPast, to: .distantPast)
        write(saved.food, SyncTable.food.rawValue)
    }

    /// Signed out or deleted: nothing of this account stays on the iPhone.
    func close() {
        store?.close()
        reset()
        AccountFolder.eraseAll(in: Self.root)
    }

    /// The server ended the session, as when the person signs out or changes their password on another phone. Only what
    /// hasn't synced stays, until they sign in here again or someone else does.
    func suspend() {
        store?.suspend()
        reset()
        AccountFolder.keepUnsent(in: Self.root)
    }

    private func reset() {
        retry?.cancel()
        retry = nil
        store = nil
        userId = nil
        saved = SavedDiary()
        changes = []
        problem = nil
        refreshedAt = .distantPast
        retryDelay = 30
    }

    // MARK: Files

    private static let profileFile = "profile.json"
    private static let resultsFile = "results.json"
    private static let importsFile = "imports.json"

    private func load<Value: Decodable>(_ name: String) -> Value? {
        guard let store, let data = try? store.folder.read(name) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    /// Best effort: without the copy, the app only needs a connection again.
    private func write<Value: Encodable>(_ value: Value, _ name: String) {
        guard let store, !store.isClosed, let data = try? JSONEncoder().encode(value) else { return }
        try? store.folder.write(data, name)
    }

    /// Imports that can be undone, newest last.
    var imports: [ImportRecord] { load(Self.importsFile) ?? [] }

    /// Throws when it can't be stored: an import without a record couldn't be undone.
    func saveImports(_ records: [ImportRecord]) throws {
        guard let store, !store.isClosed else {
            throw BackendError.message("This can't be saved on your iPhone right now. Please try again.")
        }
        try store.folder.write(JSONEncoder().encode(Array(records.suffix(20))), Self.importsFile)
    }

    // MARK: Profile

    /// Remembers the server's profile.
    func keep(_ profile: ProfileRow) {
        guard let store, profile.id == userId, profile.role == .patient,
              let data = try? JSONEncoder().encode(StoredProfile(profile)) else { return }
        saved.profile = data
        try? store.folder.write(data, Self.profileFile)
    }

    /// The last known profile, with a weight that was logged since.
    func savedProfile(userId: UUID) -> ProfileRow? {
        guard self.userId == userId, let data = saved.profile, var profile = Self.profile(in: data),
              profile.role == .patient else { return nil }
        if let weight = store?.queue.profileWeight {
            profile.weightKg = weight.kg
            profile.recomputeAutoTargets()
        }
        profile.savedCopy = data
        return profile
    }

    static func profile(in data: Data) -> ProfileRow? {
        try? JSONDecoder().decode(StoredProfile.self, from: data).profile
    }

    /// A weight to put on the profile later. Nothing else of a profile is kept to send: see `SyncQueue.profileWeight`.
    var profileWeight: SyncQueue.ProfileWeight? { store?.queue.profileWeight }

    func setProfileWeight(_ kg: Double?) throws {
        guard let store else { throw URLError(.notConnectedToInternet) }
        try store.edit { $0.profileWeight = kg.map { SyncQueue.ProfileWeight(kg: $0, at: Date()) } }
    }

    var hasUnsentWeights: Bool { store?.queue.hasChanges(in: .weights) ?? false }

    // MARK: Reading

    func lostConnection() { isConnected = false }

    func knows(_ userId: UUID) -> Bool { store != nil && self.userId == userId }

    /// The copy on this iPhone, or nil when it doesn't have all of these days.
    func known<Row: DiaryRow>(_ rows: WritableKeyPath<SavedDiary, SavedRows<Row>>, from: Date, to: Date) -> [Row]? {
        guard let store, let found = saved[keyPath: rows].rows(from: from, to: to) else { return nil }
        return store.queue.overlay(found, Row.syncTable, from: from, to: to)
    }

    /// Runs `fetch`; without a connection, answers from the copy if it has all of these days. Either way with the changes
    /// that are still waiting.
    func read<Row: DiaryRow>(_ rows: WritableKeyPath<SavedDiary, SavedRows<Row>>, userId: UUID, from: Date, to: Date,
                             fetch: () async throws -> [Row]) async throws -> [Row] {
        guard let store, userId == self.userId else { return try await fetch() }
        if !hasPath, let known = known(rows, from: from, to: to) { return known }
        let asked = Date()
        do {
            let answer = try await fetch()
            guard store === self.store else { return answer }
            isConnected = true
            let before = saved[keyPath: rows].rows
            saved[keyPath: rows].replace(store.queue.settled(answer, Row.syncTable, from: from, to: to, askedAt: asked),
                                         from: from, to: to)
            if saved[keyPath: rows].rows != before { write(saved[keyPath: rows], Row.syncTable.rawValue) }
            return store.queue.overlay(answer, Row.syncTable, from: from, to: to, askedAt: asked)
        } catch where error.isNoConnection {
            guard store === self.store else { throw error }
            isConnected = false
            guard let known = known(rows, from: from, to: to) else { throw error }
            return known
        }
    }

    /// Like `read`, for the newest rows whatever their date. Newest first.
    func readNewest<Row: DiaryRow>(_ rows: WritableKeyPath<SavedDiary, SavedRows<Row>>, userId: UUID,
                                   fetch: () async throws -> [Row]) async throws -> [Row] {
        guard let store, userId == self.userId else { return try await fetch() }
        let asked = Date()
        var found: [Row]
        do {
            found = try await fetch()
            guard store === self.store else { return found }
            isConnected = true
        } catch where error.isNoConnection {
            guard store === self.store else { throw error }
            isConnected = false
            guard saved[keyPath: rows].from != nil else { throw error }
            found = saved[keyPath: rows].rows
        }
        found = store.queue.overlay(found, Row.syncTable, from: .distantPast, to: .distantFuture, askedAt: asked)
        return found.sorted { ($0.entryDate ?? .distantPast) > ($1.entryDate ?? .distantPast) }
    }

    /// Fetches the recent past, so that it's here when the connection isn't. At most every ten minutes.
    func refreshCopy(force: Bool = false) async {
        guard let store, let userId, hasPath, force || Date().timeIntervalSince(refreshedAt) > 600 else { return }
        refreshedAt = Date()
        let today = Backend.dayInterval(Date()).start
        func daysAgo(_ days: Int) -> Date { Calendar.current.date(byAdding: .day, value: -days, to: today) ?? today }
        do {
            // Long enough for the weekly report and a month of charts; weigh-ins for the year's history.
            try await refresh(\.food, store, userId, from: daysAgo(38))
            try await refresh(\.fluids, store, userId, from: daysAgo(8))
            try await refresh(\.workouts, store, userId, from: daysAgo(38))
            try await refresh(\.weights, store, userId, from: daysAgo(400))
            try await refresh(\.vitals, store, userId, from: daysAgo(91))
            try await refresh(\.symptoms, store, userId, from: daysAgo(38))
            _ = try await Backend.shared.customFoods(matching: "")
        } catch {
            if store === self.store { refreshedAt = .distantPast }
        }
    }

    private func refresh<Row: DiaryRow>(_ rows: WritableKeyPath<SavedDiary, SavedRows<Row>>, _ store: SyncStore, _ userId: UUID,
                                        from: Date) async throws {
        let asked = Date()
        let end = asked.addingTimeInterval(60 * 86_400)  // meals can be planned ahead
        let answer: [Row] = try await Backend.shared.allRows(Row.syncTable.rawValue, by: Row.dateColumn, userId: userId,
                                                             from: from, to: end)
        guard store === self.store else { throw CancellationError() }
        saved[keyPath: rows].replaceAll(store.queue.settled(answer, Row.syncTable, from: from, to: end, askedAt: asked), from: from)
        write(saved[keyPath: rows], Row.syncTable.rawValue)
    }

    // MARK: Searches and barcodes

    func search(_ query: String, fetch: () async throws -> [FoodItem]) async throws -> [FoodItem] {
        guard let store else { return try await fetch() }
        do {
            let found = try await fetch()
            if store === self.store, !found.isEmpty {
                saved.results.searches.save(Array(found.prefix(25)), for: query)
                write(saved.results, Self.resultsFile)
            }
            return found
        } catch where error.isNoConnection {
            isConnected = false
            let found = saved.results.search(query)
            guard !found.isEmpty else { throw error }
            return found
        }
    }

    func barcode(_ code: String, fetch: () async throws -> [FoodItem]) async throws -> [FoodItem] {
        guard let store else { return try await fetch() }
        do {
            let found = try await fetch()
            if store === self.store, !found.isEmpty {
                saved.results.barcodes.save(Array(found.prefix(1)), for: code)
                write(saved.results, Self.resultsFile)
            }
            return found
        } catch where error.isNoConnection {
            isConnected = false
            guard let found = saved.results.barcodes[code] else { throw error }
            return found
        }
    }

    func readCustomFoods(fetch: () async throws -> [CustomFoodRow]) async throws -> [CustomFoodRow] {
        guard let store else { return try await fetch() }
        do {
            let foods = try await fetch()
            if store === self.store, foods != saved.results.customFoods {
                saved.results.customFoods = foods
                write(saved.results, Self.resultsFile)
            }
            return foods
        } catch where error.isNoConnection {
            isConnected = false
            guard let foods = saved.results.customFoods else { throw error }
            return foods
        }
    }

    // MARK: Changing the diary

    func insert<Row: DiaryRow>(_ rows: [Row]) async throws {
        guard !rows.isEmpty else { return }
        let new = try rows.map { (id: $0.id, payload: try SyncQueue.encode($0), title: $0.syncTitle) }
        let group = UUID()
        try await record { queue in
            var ids: [UUID] = []
            for row in new {
                ids.append(queue.insert(Row.syncTable, rowId: row.id, payload: row.payload, title: row.title, group: group))
            }
            return ids
        }
    }

    func update<Row: DiaryRow>(_ rows: [Row]) async throws {
        let new = try rows.map { (id: $0.id, payload: try SyncQueue.encode($0), title: $0.syncTitle) }
        try await record { queue in
            var ids: [UUID] = []
            for row in new {
                if let id = queue.update(Row.syncTable, rowId: row.id, payload: row.payload, title: row.title) { ids.append(id) }
            }
            return ids
        }
    }

    func delete(_ table: SyncTable, ids rowIds: [UUID]) async throws {
        let rows = rowIds.map { id in (id: id, title: changes.last { $0.rowId == id }?.title ?? saved.title(table, id)) }
        try await record { queue in
            var ids: [UUID] = []
            for row in rows {
                if let id = queue.delete(table, rowId: row.id, title: row.title) { ids.append(id) }
            }
            return ids
        }
    }

    /// Stores the change, sends it, and waits a moment for the answer. Throws when the server refuses it while the form is
    /// still open. Without an answer it's saved here and sent later.
    private func record(_ change: (inout SyncQueue) -> [UUID]) async throws {
        guard let store else { return try await sendNow(change) }
        let before = Set(store.queue.changes.map(\.id))
        let ids: [UUID]
        do {
            ids = try store.edit(change)
        } catch {
            // A full disk shouldn't stop anyone who has a connection.
            guard store.queue.isEmpty else {
                throw BackendError.message("This couldn't be saved on your iPhone. Check that it has free space and try again.")
            }
            return try await sendNow(change)
        }
        guard !ids.isEmpty else { return }
        let deadline = Date().addingTimeInterval(isConnected ? 8 : 2)
        sendWaiting()
        while isSending, !Task.isCancelled, Date() < deadline, store.queue.waiting.contains(where: { ids.contains($0.id) }) {
            try? await Task.sleep(for: .milliseconds(40))
        }
        guard store === self.store,
              let message = store.queue.failed.first(where: { ids.contains($0.id) })?.failure else { return }
        try? store.edit { $0.withdraw(ids.filter { !before.contains($0) }) }
        throw BackendError.message(message)
    }

    /// Without a copy on the iPhone: straight to the server, or an error.
    private func sendNow(_ change: (inout SyncQueue) -> [UUID]) async throws {
        var queue = SyncQueue()
        _ = change(&queue)
        while !queue.isEmpty {
            let batch = queue.nextBatch()
            switch await deliver(batch) {
            case .stored: queue.confirmed(batch.map(\.id))
            case .refused(let message), .trouble(let message): throw BackendError.message(message)
            case .noConnection, .signInNeeded: throw URLError(.notConnectedToInternet)
            }
        }
    }

    /// Sends what is waiting, if anything, in the background.
    func sendWaiting() {
        guard !isSending, hasPath, let store, !store.queue.nextBatch().isEmpty else { return }
        retry?.cancel()
        isSending = true
        Task {
            let end = await store.send { await self.deliver($0) }
            isSending = false
            guard store === self.store else { return sendWaiting() }  // for whoever signed in meanwhile
            problem = nil
            switch end {
            case .done:
                isConnected = true
                retryDelay = 30
                await onSynced?()
                return
            case .noConnection: isConnected = false
            case .trouble(let message): problem = message
            case .signInNeeded, .stopped: break
            }
            let delay = retryDelay
            retryDelay = min(retryDelay * 2, 300)
            retry = Task {
                try? await Task.sleep(for: .seconds(delay))
                if !Task.isCancelled { sendWaiting() }
            }
        }
    }

    /// Sends one change, or several inserts as one request.
    private func deliver(_ batch: [PendingChange]) async -> ServerAnswer {
        guard let first = batch.first else { return .stored }
        // Never with someone else's session.
        if let userId, userId != Backend.shared.userId { return .signInNeeded }
        do {
            try Self.checkTestConnection()
            if first.action == .delete {
                try await Backend.shared.client.from(first.table.rawValue).delete().eq("id", value: first.rowId).execute()
                return .stored
            }
            switch first.table {
            case .food: try await send(batch, as: FoodLogRow.self)
            case .fluids: try await send(batch, as: FluidLogRow.self)
            case .weights: try await send(batch, as: WeightLogRow.self)
            case .workouts: try await send(batch, as: WorkoutRow.self)
            case .vitals: try await send(batch, as: VitalLogRow.self)
            case .symptoms: try await send(batch, as: SymptomLogRow.self)
            }
            return .stored
        } catch let error as PostgrestError {
            return .from(code: error.code, message: error.message)
        } catch is DecodingError {
            return .refused("This entry can't be read anymore.")
        } catch {
            return .noConnection
        }
    }

    private func send<Row: DiaryRow>(_ batch: [PendingChange], as type: Row.Type) async throws {
        let minerals = Backend.shared.hasMinerals
        let rows = try batch.map {
            try JSONDecoder().decode(Row.self, from: $0.payload ?? Data()).forServer(minerals: minerals)
        }
        let table = Backend.shared.client.from(Row.syncTable.rawValue)
        if batch[0].action == .insert {
            // An id the server already has was stored by an earlier try whose answer got lost.
            try await table.upsert(rows, onConflict: "id", returning: .minimal, ignoreDuplicates: !batch[0].replacesStored).execute()
        } else {
            try await table.update(rows[0]).eq("id", value: rows[0].id).execute()
        }
    }

    // MARK: What failed

    func tryAgain(_ change: PendingChange) {
        try? store?.edit { $0.retry(rowId: change.rowId) }
        sendWaiting()
    }

    func discard(_ change: PendingChange) throws {
        try store?.edit { $0.discard(rowId: change.rowId) }
        if change.action == .insert { try correctProfileWeight(change, to: nil) }
    }

    /// A weigh-in that was fixed or given up must not still become the profile weight, which sets the calorie target.
    func correctProfileWeight(_ change: PendingChange, to kg: Double?) throws {
        guard change.table == .weights, let pending = profileWeight, let data = change.payload,
              let old = try? JSONDecoder().decode(WeightLogRow.self, from: data), old.weightKg == pending.kg else { return }
        try setProfileWeight(kg)
    }

    // MARK: Testing

    /// UI tests start the app with -NVOffline to see it without a connection.
    static func checkTestConnection() throws {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-NVOffline") { throw URLError(.notConnectedToInternet) }
        #endif
    }
}

extension Error {
    /// No answer from the server at all.
    var isNoConnection: Bool {
        let error = self as NSError
        return error.domain == NSURLErrorDomain && error.code != NSURLErrorCancelled
    }
}
