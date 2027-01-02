import Foundation

/// The diary tables that can be changed without a connection. Raw values are the server's table names.
public enum SyncTable: String, Codable, CaseIterable, Sendable {
    case food = "food_logs", fluids = "fluid_logs", weights = "weight_logs", workouts
    case vitals = "vital_logs", symptoms = "symptom_logs"
}

/// One change to a diary row that the server hasn't confirmed yet.
public struct PendingChange: Codable, Equatable, Identifiable, Sendable {
    public enum Action: String, Codable, Sendable { case insert, update, delete }

    public let id: UUID
    public let table: SyncTable
    public let rowId: UUID
    public let action: Action
    /// The whole row as JSON (`SyncQueue.encode`); nil for a delete.
    public internal(set) var payload: Data?
    /// What to call it on the sync screen.
    public internal(set) var title: String
    public let madeAt: Date
    /// Entries saved together are sent together, and refused together.
    public internal(set) var group: UUID
    /// It was sent at least once, so the server may have it even though no answer came.
    public internal(set) var sent = false
    /// How often the server answered with a problem that may pass.
    public internal(set) var troubles = 0
    /// Why the server will never take it as it is; nil while it's waiting.
    public internal(set) var failure: String?
    /// Sent more than once: an earlier try may have been stored although a later one was refused. Nil = no.
    var mayBeStored: Bool?
    /// An insert that has to replace the row if the server has it after all. Nil = no.
    var replaces: Bool?
    public var replacesStored: Bool { replaces == true }
}

/// Changes to one account's diary, oldest first, until the server has confirmed them. Every row carries its own id and
/// inserts of an id the server already has are ignored there, so sending a change again never stores it twice.
public struct SyncQueue: Codable, Equatable, Sendable {
    public private(set) var changes: [PendingChange] = []
    /// A weight that should become the profile weight once there is a connection. Only the number is kept: saving a whole
    /// profile from here could put back targets that a doctor has changed since.
    public var profileWeight: ProfileWeight?
    /// Changes in the file that this version couldn't read.
    public internal(set) var unreadable = 0
    /// Confirmed a moment ago. An answer that was already on its way may not have them yet. Not stored.
    private var finished: [Finished] = []

    public struct ProfileWeight: Codable, Equatable, Sendable {
        public var kg: Double
        public var at: Date
        public init(kg: Double, at: Date) {
            self.kg = kg
            self.at = at
        }
    }

    private struct Finished: Equatable, Sendable {
        let change: PendingChange
        let at: Date
    }

    /// A problem that keeps coming back is treated as final, so it can't hold up everything behind it.
    static let maxTroubles = 5
    static let maxBatch = 100

    public init() {}

    private enum CodingKeys: String, CodingKey { case changes, profileWeight }

    public init(from decoder: Decoder) throws {
        struct Lossy: Decodable {
            let change: PendingChange?
            init(from decoder: Decoder) throws { change = try? PendingChange(from: decoder) }
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let all = try c.decode([Lossy].self, forKey: .changes)
        changes = all.compactMap(\.change)
        unreadable = all.count - changes.count
        profileWeight = try c.decodeIfPresent(ProfileWeight.self, forKey: .profileWeight)
    }

    public var isEmpty: Bool { changes.isEmpty }
    public var waiting: [PendingChange] { changes.filter { $0.failure == nil } }
    public var failed: [PendingChange] { changes.filter { $0.failure != nil } }
    public func hasChanges(in table: SyncTable) -> Bool { changes.contains { $0.table == table } }

    public static func encode<Row: Encodable>(_ row: Row) throws -> Data { try JSONEncoder().encode(row) }

    // MARK: Changing the diary

    /// Returns the new change's id.
    @discardableResult
    public mutating func insert(_ table: SyncTable, rowId: UUID, payload: Data, title: String, group: UUID = UUID(),
                                at now: Date = Date()) -> UUID {
        append(table, rowId, .insert, payload, title, group, now)
    }

    /// Returns the id of the change that carries the edit, or nil when the row is already being deleted.
    @discardableResult
    public mutating func update(_ table: SyncTable, rowId: UUID, payload: Data, title: String, at now: Date = Date()) -> UUID? {
        if let i = changes.lastIndex(where: { $0.table == table && $0.rowId == rowId }) {
            if changes[i].action == .delete { return nil }
            // Not on the server yet, or refused there: what waits simply takes the new values. Something already sent
            // must stay as it is, because the server may have taken it.
            if !changes[i].sent || changes[i].failure != nil {
                changes[i].payload = payload
                changes[i].title = title
                if changes[i].failure != nil { reopen(i) }
                return changes[i].id
            }
        }
        return append(table, rowId, .update, payload, title, UUID(), now)
    }

    /// Returns the delete's id, or nil when there is nothing left to tell the server.
    @discardableResult
    public mutating func delete(_ table: SyncTable, rowId: UUID, title: String, at now: Date = Date()) -> UUID? {
        let own = changes.filter { $0.table == table && $0.rowId == rowId }
        if let waiting = own.first(where: { $0.action == .delete && $0.failure == nil }) { return waiting.id }
        let dropped = own.filter { !$0.sent || $0.failure != nil }
        changes.removeAll { change in dropped.contains { $0.id == change.id } }
        // The server never got it.
        if dropped.contains(where: { $0.action == .insert && $0.mayBeStored != true }) { return nil }
        return append(table, rowId, .delete, nil, title, UUID(), now)
    }

    private mutating func append(_ table: SyncTable, _ rowId: UUID, _ action: PendingChange.Action, _ payload: Data?,
                                 _ title: String, _ group: UUID, _ now: Date) -> UUID {
        let change = PendingChange(id: UUID(), table: table, rowId: rowId, action: action, payload: payload, title: title,
                                   madeAt: now, group: group)
        changes.append(change)
        return change.id
    }

    // MARK: Sending

    /// What to send next: one change, or the inserts that were saved together. A refused change holds up only its own row.
    public func nextBatch() -> [PendingChange] {
        var refused = Set<UUID>()
        for (i, change) in changes.enumerated() {
            if change.failure != nil {
                refused.insert(change.rowId)
            } else if !refused.contains(change.rowId) {
                guard change.action == .insert else { return [change] }
                let together = changes[i...].filter {
                    $0.action == .insert && $0.group == change.group && $0.table == change.table && $0.failure == nil
                }
                return Array(together.prefix(Self.maxBatch))
            }
        }
        return []
    }

    /// Call, and store the queue, before sending.
    public mutating func willSend(_ ids: [UUID]) {
        for i in changes.indices where ids.contains(changes[i].id) {
            if changes[i].sent { changes[i].mayBeStored = true }
            changes[i].sent = true
        }
    }

    public mutating func confirmed(_ ids: [UUID], at now: Date = Date()) {
        finished.removeAll { now.timeIntervalSince($0.at) > 600 }
        finished += changes.filter { ids.contains($0.id) }.map { Finished(change: $0, at: now) }
        changes.removeAll { ids.contains($0.id) }
    }

    /// The server will never take these as they are.
    public mutating func refused(_ ids: [UUID], message: String) {
        for id in ids {
            guard let i = changes.firstIndex(where: { $0.id == id }) else { continue }
            let change = changes[i]
            let later = changes[(i + 1)...].filter { $0.table == change.table && $0.rowId == change.rowId }
            guard let last = later.last else {
                changes[i].failure = message
                continue
            }
            // Changed again while it was on its way. Only the newest version matters now.
            changes.removeAll { later.map(\.id).contains($0.id) }
            guard change.action == .insert else {
                changes[i] = last
                continue
            }
            if last.action == .delete {
                if change.mayBeStored == true { changes[i] = last } else { changes.remove(at: i) }
            } else {
                changes[i].payload = last.payload
                changes[i].title = last.title
                reopen(i)
            }
        }
    }

    /// The server answered with something that may pass. After a few times it counts as refused.
    public mutating func trouble(_ ids: [UUID], message: String) {
        for i in changes.indices where ids.contains(changes[i].id) { changes[i].troubles += 1 }
        refused(changes.filter { ids.contains($0.id) && $0.troubles >= Self.maxTroubles }.map(\.id), message: message)
    }

    // MARK: What failed

    public mutating func retry(rowId: UUID) {
        for i in changes.indices where changes[i].rowId == rowId && changes[i].failure != nil { reopen(i) }
    }

    /// Gives up the unsaved changes to a row; the diary goes back to what the server has.
    public mutating func discard(rowId: UUID) { changes.removeAll { $0.rowId == rowId } }

    /// Takes back changes that were just refused, because the form they came from is still open.
    public mutating func withdraw(_ ids: [UUID]) { changes.removeAll { ids.contains($0.id) && $0.failure != nil } }

    private mutating func reopen(_ i: Int) {
        changes[i].failure = nil
        changes[i].troubles = 0
        changes[i].sent = false  // a refused row isn't on the server, or is replaced there
        changes[i].replaces = changes[i].mayBeStored
        changes[i].group = UUID()  // alone, so that it can't hold back the others it was saved with
    }

    // MARK: Showing

    /// The server's rows with everything that it doesn't have yet. `askedAt`: when the server was asked for `rows`.
    public func overlay<Row: RetryableEntry & Decodable>(_ rows: [Row], _ table: SyncTable, from: Date, to: Date,
                                                         askedAt: Date? = nil) -> [Row] {
        let missed = missed(since: askedAt)
        return Self.apply(missed + changes, to: rows, table, from: from, to: to)
    }

    /// `rows` as the server has them by now: only with the changes it confirmed after it was asked.
    public func settled<Row: RetryableEntry & Decodable>(_ rows: [Row], _ table: SyncTable, from: Date, to: Date,
                                                         askedAt: Date) -> [Row] {
        Self.apply(missed(since: askedAt), to: rows, table, from: from, to: to)
    }

    private func missed(since askedAt: Date?) -> [PendingChange] {
        askedAt.map { asked in finished.filter { $0.at >= asked }.map(\.change) } ?? []
    }

    static func apply<Row: RetryableEntry & Decodable>(_ changes: [PendingChange], to rows: [Row], _ table: SyncTable,
                                                               from: Date, to: Date) -> [Row] {
        let own = changes.filter { $0.table == table }
        guard !own.isEmpty else { return rows }
        var out = rows
        for change in own {
            if change.action == .delete {
                out.removeAll { $0.id == change.rowId }
            } else if let payload = change.payload, let row = try? JSONDecoder().decode(Row.self, from: payload) {
                out.removeAll { $0.id == change.rowId }
                if let date = row.entryDate, from <= date, date < to { out.append(row) }
            }
        }
        return out.sorted { ($0.entryDate ?? .distantPast, $0.id.uuidString) < ($1.entryDate ?? .distantPast, $1.id.uuidString) }
    }
}

/// How the server took a change.
public enum ServerAnswer: Equatable, Sendable {
    case stored
    /// No answer: it may or may not have arrived.
    case noConnection
    /// It didn't know who was asking: an expired session that couldn't be renewed yet.
    case signInNeeded
    /// The data itself isn't acceptable.
    case refused(String)
    /// A problem that may pass.
    case trouble(String)

    /// From a PostgREST or Postgres error code.
    public static func from(code: String?, message: String) -> ServerAnswer {
        let code = code ?? ""
        // 08 connection, 53 out of resources, 57 shutting down, 58 system error, XX internal; PGRST00x no database.
        if ["08", "53", "57", "58", "XX", "PGRST00"].contains(where: code.hasPrefix) { return .noConnection }
        if code.hasPrefix("PGRST3") { return .signInNeeded }
        if code == "42501" { return message.contains("row-level security") ? .refused(message) : .signInNeeded }
        // 22 bad value, 23 broken rule. A row that's already there (23505) isn't an error: inserts ignore it.
        if code.hasPrefix("22") || code.hasPrefix("23") || code == "P0001" { return .refused(message) }
        return .trouble(message)
    }
}
