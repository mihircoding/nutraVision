import Foundation

/// An entry the app creates and saves with an id of its own.
public protocol RetryableEntry: Equatable {
    var id: UUID { get set }
    /// When it happened, if it has a time. Set to "now" on every attempt by some forms, so it may move on a retry.
    var entryDate: Date? { get set }
}

/// Recognizes "Save" tapped again after a failure. When the reply got lost, the first attempt may have been
/// saved, so the retry must use the same ids: then the server refuses the copy instead of storing it twice.
public final class RetryMemory<Entry: RetryableEntry> {
    private var entries: [Entry] = []
    private var firstTried = Date.distantPast
    /// Later than this, the same thing logged again is a new entry.
    private static var window: TimeInterval { 600 }

    public init() {}

    /// The entries to send, and whether they were already sent before.
    public func attempt(_ new: [Entry], now: Date = Date()) -> (entries: [Entry], isRetry: Bool) {
        let elapsed = now.timeIntervalSince(firstTried)
        // The very same entries, kept by the screen until they're saved: a retry however late it comes.
        if !entries.isEmpty, entries == new { return (entries, true) }
        if !entries.isEmpty, elapsed <= Self.window, entries.count == new.count,
           zip(entries, new).allSatisfy({ Self.isSame($0, $1, elapsed: elapsed) }) {
            return (entries, true)
        }
        entries = new
        firstTried = now
        return (new, false)
    }

    public func succeeded() { entries = [] }

    private static func isSame(_ old: Entry, _ new: Entry, elapsed: TimeInterval) -> Bool {
        var new = new
        new.id = old.id
        if let a = old.entryDate, let b = new.entryDate, (0...(elapsed + 1)).contains(b.timeIntervalSince(a)) {
            new.entryDate = a
        }
        return new == old
    }
}
