import Foundation

/// A folder with one account's offline copy: readable only while the phone is unlocked, and never in a backup.
public struct AccountFolder: Sendable {
    public let url: URL

    public init(root: URL, userId: UUID) { url = root.appendingPathComponent(userId.uuidString, isDirectory: true) }

    public var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    public func create() throws {
        // The rest every time: the app may have been closed right after the folder was made.
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        #endif
        #if canImport(Darwin)
        var folder = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #endif
    }

    public func write(_ data: Data, _ name: String) throws {
        try data.write(to: url.appendingPathComponent(name), options: [.atomic, .completeFileProtection])
    }

    /// Nil when there is no such file. Throws when there is one that can't be read now, as on a locked phone.
    public func read(_ name: String) throws -> Data? {
        let file = url.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        return try Data(contentsOf: file)
    }

    public func erase() { try? FileManager.default.removeItem(at: url) }

    /// Removes every account's copy but one.
    public static func eraseAll(in root: URL, except userId: UUID? = nil) {
        let keep = userId?.uuidString
        for folder in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        where folder.lastPathComponent != keep { try? FileManager.default.removeItem(at: folder) }
    }

    /// For when the server ended the session: leaves only what was never sent, to sync once that person signs in again.
    /// After 30 days that goes too, as the account may have been deleted on another phone.
    public static func keepUnsent(in root: URL, now: Date = Date()) {
        let files = FileManager.default
        for folder in (try? files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] {
            for file in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            where file.lastPathComponent != unsentFile { try? files.removeItem(at: file) }
            let changed = try? files.attributesOfItem(atPath: folder.appendingPathComponent(unsentFile).path)[.modificationDate] as? Date
            if now.timeIntervalSince(changed ?? .distantPast) > 30 * 86_400 { try? files.removeItem(at: folder) }
        }
    }

    static let unsentFile = "waiting.json"
}

/// An account's `SyncQueue` on disk. Each step is stored before the next one starts, so the app can be closed at any
/// moment: at worst a change is sent a second time, which the server ignores.
@MainActor
public final class SyncStore {
    public enum End: Equatable, Sendable {
        /// Nothing left to send (refused changes may remain).
        case done
        case noConnection
        case signInNeeded
        case trouble(String)
        /// The account was closed meanwhile, or the phone is locked.
        case stopped
    }

    public private(set) var queue: SyncQueue
    public let folder: AccountFolder
    public private(set) var isClosed = false
    public var onChange: (() -> Void)?
    /// Gets what the server confirmed, just before it leaves the queue.
    public var onStored: (([PendingChange]) -> Void)?
    private var isSending = false
    private static let file = AccountFolder.unsentFile

    /// Throws when the stored changes can't be read right now: starting empty would overwrite them.
    public init(folder: AccountFolder) throws {
        try folder.create()
        self.folder = folder
        queue = SyncQueue()
        guard let data = try folder.read(Self.file) else { return }
        do { queue = try JSONDecoder().decode(SyncQueue.self, from: data) } catch { queue.unreadable = 1 }
    }

    /// Changes the queue and stores it, or throws and leaves it as it was.
    @discardableResult
    public func edit<T>(_ change: (inout SyncQueue) throws -> T) throws -> T {
        guard !isClosed else { throw CancellationError() }
        var updated = queue
        let result = try change(&updated)
        try folder.write(JSONEncoder().encode(updated), Self.file)
        queue = updated
        onChange?()
        return result
    }

    /// Sends what is waiting, oldest first, until it's all there or something stops it. One run at a time.
    public func send(_ deliver: ([PendingChange]) async -> ServerAnswer) async -> End {
        guard !isSending else { return .stopped }
        isSending = true
        defer { isSending = false }
        while !isClosed {
            let batch = queue.nextBatch()
            guard !batch.isEmpty else { return .done }
            let ids = batch.map(\.id)
            // Not stored, not sent: after a crash an edit would be merged into an insert that the server already has.
            do { try edit { $0.willSend(ids) } } catch { return .stopped }
            let answer = await deliver(batch)
            guard !isClosed else { return .stopped }
            switch answer {
            case .stored:
                onStored?(batch)
                settle { $0.confirmed(ids) }
            case .refused(let message): settle { $0.refused(ids, message: message) }
            case .trouble(let message):
                settle { $0.trouble(ids, message: message) }
                return .trouble(message)
            case .noConnection: return .noConnection
            case .signInNeeded: return .signInNeeded
            }
        }
        return .stopped
    }

    /// The server's answer counts even when it can't be stored: a change sent again after a restart does no harm.
    private func settle(_ change: (inout SyncQueue) -> Void) {
        change(&queue)
        if let data = try? JSONEncoder().encode(queue) { try? folder.write(data, Self.file) }
        onChange?()
    }

    /// Signed out: nothing may be written, sent or kept from here on.
    public func close() {
        isClosed = true
        queue = SyncQueue()
        folder.erase()
        onChange?()
    }

    /// The server ended the session. What was never sent stays on disk for when the same person signs in again.
    public func suspend() {
        guard !queue.isEmpty || queue.profileWeight != nil else { return close() }
        isClosed = true
        queue = SyncQueue()
        onChange?()
    }
}
