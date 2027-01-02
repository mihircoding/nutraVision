import Foundation

/// The server's recent rows of one table, kept on the phone. It only answers for the days it has in full: a partial
/// answer would read as "nothing logged".
public struct SavedRows<Row: RetryableEntry & Codable>: Codable {
    /// Everything from here on was fetched; nil before the first time.
    public private(set) var from: Date?
    public private(set) var rows: [Row] = []

    public init() {}

    /// A fresh copy of everything since `from`.
    public mutating func replaceAll(_ rows: [Row], from: Date) {
        self.rows = rows
        self.from = from
    }

    /// What the server has between two dates now.
    public mutating func replace(_ new: [Row], from start: Date, to end: Date) {
        guard let from else { return }
        rows.removeAll { row in row.entryDate.map { start <= $0 && $0 < end } ?? false || new.contains { $0.id == row.id } }
        rows += new.filter { ($0.entryDate ?? .distantPast) >= from }
        rows.sort { ($0.entryDate ?? .distantPast, $0.id.uuidString) < ($1.entryDate ?? .distantPast, $1.id.uuidString) }
    }

    /// The server has just confirmed these. Without them an entry would be gone from the screen until the next fetch.
    public mutating func add(_ stored: [PendingChange], _ table: SyncTable) {
        guard let from else { return }
        rows = SyncQueue.apply(stored, to: rows, table, from: from, to: .distantFuture)
    }

    /// Nil when some of those days aren't here.
    public func rows(from start: Date, to end: Date) -> [Row]? {
        guard let from, from <= start else { return nil }
        return rows.filter { row in row.entryDate.map { start <= $0 && $0 < end } ?? false }
    }
}

/// The newest results by key, oldest dropped first.
public struct RecentResults<Value: Codable>: Codable {
    private struct Entry: Codable {
        let key: String
        let value: Value
    }

    private var entries: [Entry] = []  // newest last
    private let limit: Int

    public init(limit: Int) { self.limit = limit }

    public var count: Int { entries.count }
    /// Newest first.
    public var values: [Value] { entries.reversed().map(\.value) }

    public static func key(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public mutating func save(_ value: Value, for text: String) {
        let key = Self.key(text)
        entries.removeAll { $0.key == key }
        entries.append(Entry(key: key, value: value))
        entries.removeFirst(max(entries.count - limit, 0))
    }

    public subscript(text: String) -> Value? {
        let key = Self.key(text)
        return entries.last { $0.key == key }?.value
    }
}
