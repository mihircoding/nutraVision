import Foundation
import NutraCore
import Observation
import UserNotifications

/// The signed-in person's fasts, shared by the fasting screen and the question after food is logged.
@Observable
@MainActor
final class FastingModel {
    static let shared = FastingModel()

    private var rows: [FastRow] = []
    private var owner: UUID?

    private init() {}

    /// Newest first. Empty until loaded, and never someone else's after the account changed.
    var fasts: [FastRow] { isLoaded ? rows : [] }
    var isLoaded: Bool { owner != nil && owner == Backend.shared.userId }

    func running(at now: Date = Date()) -> FastRow? { fasts.first { $0.span.isRunning(at: now) } }

    func load() async throws {
        guard let userId = Backend.shared.userId else { return }
        let fresh = try await Backend.shared.fasts(userId: userId)
        guard Backend.shared.userId == userId else { return }
        rows = fresh
        owner = userId
        if let fast = running() { await FastingReminder.schedule(for: fast.span) } else { FastingReminder.cancel() }
    }

    func start(_ plan: FastingPlan) async throws {
        guard let userId = Backend.shared.userId, isLoaded, running() == nil else { return }
        let saved = try await Backend.shared.insertFast(FastRow(userId: userId, startedAt: Date(), plan: plan))
        if !rows.contains(where: { $0.id == saved.id }) { rows.insert(saved, at: 0) }
        await FastingReminder.schedule(for: saved.span)
    }

    func stop(_ fast: FastRow, at date: Date = Date()) async throws {
        // Past the planned end it has already ended by itself.
        if date < fast.span.plannedEnd {
            let end = max(date, fast.startedAt)
            try await Backend.shared.setFastEnd(id: fast.id, end)
            change(fast.id) { $0.endedAt = end }
        }
        FastingReminder.cancel()
    }

    func setStart(_ fast: FastRow, to start: Date) async throws {
        try await Backend.shared.setFastStart(id: fast.id, start)
        change(fast.id) { $0.startedAt = start }
        if let fast = running() { await FastingReminder.schedule(for: fast.span) }
    }

    func delete(_ fast: FastRow) async throws {
        let wasRunning = fast.span.isRunning(at: Date())
        try await Backend.shared.deleteFast(id: fast.id)
        rows.removeAll { $0.id == fast.id }
        if wasRunning { FastingReminder.cancel() }
    }

    private func change(_ id: UUID, _ edit: (inout FastRow) -> Void) {
        guard let i = rows.firstIndex(where: { $0.id == id }) else { return }
        edit(&rows[i])
    }
}

/// Local notifications for the running fast. They don't say what the timer is for: others may see the lock screen.
enum FastingReminder: String, CaseIterable {
    case hourBefore, end

    var key: String { "fasting.reminder.\(rawValue)" }
    private var id: String { "fasting.\(rawValue)" }

    var title: String { self == .end ? "When the fast ends" : "An hour before it ends" }

    private func date(_ fast: FastingSpan) -> Date { fast.plannedEnd.addingTimeInterval(self == .end ? 0 : -3600) }

    /// Replaces what was scheduled before with the reminders that are switched on and still to come.
    static func schedule(for fast: FastingSpan) async {
        cancel()
        for reminder in allCases where UserDefaults.standard.bool(forKey: reminder.key) {
            let wait = reminder.date(fast).timeIntervalSinceNow
            guard wait > 1 else { continue }
            let content = UNMutableNotificationContent()
            content.title = reminder == .end ? "Your timer is done" : "One hour left on your timer"
            content.body = "Open NutraVision to see it."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: reminder.id, content: content, trigger: trigger))
        }
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: allCases.map(\.id))
    }

    /// Forgets the person's answers too, for when they sign out or delete the account.
    static func removeAll() {
        cancel()
        for key in allCases.map(\.key) + [FastingConsent.key, FastingPromptMemory.key] { UserDefaults.standard.removeObject(forKey: key) }
    }
}

/// Which conditions the person said their doctor agreed to fasting with. A new condition asks again.
enum FastingConsent {
    static let key = "fasting.askedDoctorAbout"
    static func text(_ conditions: [String]) -> String { FastingRules.askDoctor(conditions).joined(separator: ",") }
}

/// The foods someone already chose to keep fasting after, so each one asks only once.
enum FastingPromptMemory {
    static let key = "fasting.keptAfterFoods"

    static func contains(_ id: UUID) -> Bool { (UserDefaults.standard.stringArray(forKey: key) ?? []).contains(id.uuidString) }
    static func remember(_ ids: [UUID]) { UserDefaults.standard.set(ids.map(\.uuidString), forKey: key) }
}
