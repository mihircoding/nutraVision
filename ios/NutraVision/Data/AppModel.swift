import Foundation
import NutraCore
import Observation
import OSLog
import Supabase

let startupLog = Logger(subsystem: "com.nutravision.app", category: "Startup")

/// App-wide state: who is signed in, their profile and today's totals.
@Observable
@MainActor
final class AppModel {
    enum Phase { case loading, signedOut, secondStep, onboarding, patient, doctor }

    var phase: Phase = .loading
    var profile: ProfileRow?
    var today: DayModel?
    var banner: String?
    /// Bumped when a weight is logged so the Dashboard sparkline reloads.
    var weightsVersion = 0
    /// Bumped whenever today's food or exercise is reloaded, so screens that summarize days (Progress) refresh.
    var logsVersion = 0
    /// Bumped when a blood pressure or glucose reading is logged or deleted.
    var vitalsVersion = 0
    /// Bumped when a symptom diary entry is logged or deleted.
    var symptomsVersion = 0
    /// Set after a password-reset link signed the user in; RootView then asks for the new password.
    var choosingNewPassword = false

    /// A reset email's link: sign in with its one-time code, then ask for a new password.
    func openPasswordResetLink(_ url: URL) async {
        do {
            try await Backend.shared.openPasswordResetLink(url)
            choosingNewPassword = true
        } catch {
            banner = "That reset link didn't work (\(error.localizedDescription)). Links expire after an hour; request a new one."
        }
    }

    var targets: Targets { profile?.targets ?? .defaults }

    /// The calorie target, plus today's exercise when the profile adds it back.
    var dailyGoalKcal: Double { goalKcal(for: today) }

    /// Exercise kcal that count toward the goal for `day`: zero unless the profile adds exercise back.
    func countedExerciseKcal(for day: DayModel?) -> Double {
        Self.countedExerciseKcal(addExerciseKcal: profile?.addExerciseKcal == true, day: day)
    }

    /// The one goal definition: kcal target plus that day's counted exercise.
    func goalKcal(for day: DayModel?) -> Double {
        Self.goalKcal(targets: targets, addExerciseKcal: profile?.addExerciseKcal == true, day: day)
    }

    static func countedExerciseKcal(addExerciseKcal: Bool, day: DayModel?) -> Double {
        addExerciseKcal ? (day?.exerciseKcal ?? 0) : 0
    }

    /// Also used for a patient's profile in the doctor's read-only diary.
    static func goalKcal(targets: Targets, addExerciseKcal: Bool, day: DayModel?) -> Double {
        targets.kcal + countedExerciseKcal(addExerciseKcal: addExerciseKcal, day: day)
    }

    /// Follows the auth state for the app's lifetime; call once from the root view's `.task`.
    func start() async {
        DiaryExport.removeFiles()  // left behind when the app was closed while sharing one
        startupLog.debug("start: subscribing to auth state")
        for await (event, session) in Backend.shared.client.auth.authStateChanges {
            startupLog.debug("auth event \(String(describing: event), privacy: .public), session: \(session != nil), expired: \(session?.isExpired ?? false)")
            if let session {
                // A reset link can switch accounts without a sign-out: never show one person's data to the next.
                let switched = profile.map { $0.id != session.user.id } ?? false
                if switched {
                    forgetAccount()
                    phase = .loading
                }
                // Not awaited: on a bad network a load can take minutes, and a sign-out arriving
                // meanwhile must still be handled straight away.
                if event == .initialSession || event == .signedIn || switched { startLoad(userId: session.user.id) }
            } else {
                forgetAccount()
                choosingNewPassword = false  // the sheet can't save without a session
                phase = .signedOut
            }
        }
    }

    /// Everything on this iPhone that belongs to the account that was signed in. The server can end a session too
    /// (signed out or deleted on another phone), so this doesn't rely on the Sign out button.
    private func forgetAccount() {
        currentLoad?.task.cancel()
        currentLoad = nil
        profile = nil
        today = nil
        banner = nil
        UserDefaults.standard.removeObject(forKey: AIConsent.key)  // ask whoever signs in next
        DailyReminder.removeAll()
        DiaryExport.removeFiles()
        PlannerChoices.forget()
    }

    /// Saves the profile, recomputing targets first while they are automatic.
    func saveProfile(_ profile: ProfileRow) async throws {
        var updated = profile
        updated.conditions = ConditionCatalog.normalized(updated.conditions)
        if updated.targetsSource == .auto {
            updated.targets = TargetCalculator.targets(stats: updated.bodyStats, conditionIds: updated.conditions,
                                                       weeklyRateKg: updated.weeklyRateKg)
        }
        try await Backend.shared.updateProfile(updated)
        guard Backend.shared.userId == updated.id else { return }  // signed out meanwhile: don't bring the account back
        self.profile = updated
        if updated.role == .patient { phase = updated.heightCm == nil ? .onboarding : .patient }
    }

    func refresh() async {
        guard let userId = Backend.shared.userId else { return }
        startupLog.debug("refresh: reloading")
        rollOverIfNeeded()  // now, not when the network answers: yesterday's totals must not read as today's
        await startLoad(userId: userId).value
        // Best-effort: a failed import keeps its anchors and is retried on the next refresh.
        if profile?.role == .patient, HealthSync.shared.isConnected {
            do {
                try await HealthSync.shared.importNew(userId: userId) { try await adoptImported($0, userId: userId) }
            } catch {
                #if DEBUG
                print("Health import skipped: \(error)")
                #endif
            }
            try? await reloadToday()  // imported workouts, even when the weights failed
        }
        try? await dropProfileWeight(userId: userId)  // one that a lost connection interrupted
    }

    /// A weigh-in from a smart scale counts like one typed here: the charts reload, and a recent one that is
    /// the newest on record becomes the profile weight, which recomputes automatic targets.
    func adoptImported(_ newest: WeightLogRow?, userId: UUID) async throws {
        weightsVersion += 1
        try await dropProfileWeight(userId: userId)
        guard let weighIn = newest else { return }
        guard weighIn.measuredAt > Date().addingTimeInterval(-7 * 86_400),
              NumberInput.bodyWeightKg.contains(weighIn.weightKg),
              try await Backend.shared.latestWeight(userId: weighIn.userId)?.healthkitUuid == weighIn.healthkitUuid,
              profile?.id == weighIn.userId, profile?.weightKg != weighIn.weightKg else { return }
        // The server's copy: a save sends every column, and a stale one could undo targets a doctor just set.
        var current = try await Backend.shared.profile(id: weighIn.userId)
        current.weightKg = weighIn.weightKg
        try await saveProfile(current)
    }

    /// The latest weigh-in, kept in `DroppedWeight`, was deleted (a slip, or someone else on the smart scale). If it had become the
    /// profile weight, the one before it takes over, or it would go on setting the calorie target.
    func dropProfileWeight(userId: UUID) async throws {
        guard let kg = DroppedWeight.kg(userId: userId) else { return }
        var current = try await Backend.shared.profile(id: userId)
        if let weight = current.weightKg, abs(weight - kg) < 0.05,
           let previous = try await Backend.shared.latestWeight(userId: userId),
           NumberInput.bodyWeightKg.contains(previous.weightKg) {
            current.weightKg = previous.weightKg
            try await saveProfile(current)
        }
        DroppedWeight.forget(userId: userId)
    }

    /// Starts a new `today` when the date has rolled over (the app stayed open past midnight).
    func rollOverIfNeeded() {
        guard let current = today, !Calendar.current.isDateInToday(current.date) else { return }
        today = DayModel(userId: current.userId, date: Date())
    }

    /// Reloads today's logs and tells day summaries to refresh.
    func reloadToday() async throws {
        rollOverIfNeeded()
        try await today?.load()
        logsVersion += 1
    }

    /// The profile load in flight, if any. Only one runs at a time and the newest wins: at launch the
    /// initial session and the scene becoming active both ask for a load, so the first is cancelled
    /// rather than loading the day twice, and a refresh after an edit never reuses an older load.
    @ObservationIgnored private var currentLoad: (token: UUID, task: Task<Void, Never>)?

    @discardableResult
    private func startLoad(userId: UUID) -> Task<Void, Never> {
        currentLoad?.task.cancel()
        let token = UUID()
        let task = Task {
            await load(userId: userId)
            if currentLoad?.token == token { currentLoad = nil }
        }
        currentLoad = (token, task)
        return task
    }

    private func load(userId: UUID) async {
        let started = Date()
        startupLog.debug("load: fetching profile")
        do {
            var profile = try await Backend.shared.profile(id: userId)
            startupLog.debug("load: profile arrived after \(Date().timeIntervalSince(started), format: .fixed(precision: 1))s")
            try Task.checkCancellation()  // signed out (or switched user) while fetching
            // Without the code the server hides every patient, which would read as "no patients".
            if profile.role == .doctor, try await Backend.shared.needsSecondStep() {
                try Task.checkCancellation()
                banner = nil
                phase = .secondStep
                return
            }
            // First load after a doctor signed up (retried by refresh()).
            if profile.role == .doctor, (profile.licenseNumber ?? "").isEmpty,
               userId == Backend.shared.userId, let creds = Backend.shared.signUpCredentials {
                profile.specialty = creds.specialty
                profile.licenseNumber = creds.license
                try await Backend.shared.updateProfile(profile)
                try Task.checkCancellation()  // a sign-out during the update must not bring the doctor tabs back
            }
            banner = nil
            self.profile = profile
            guard profile.role == .patient else {
                today = nil
                phase = .doctor
                return
            }
            phase = profile.heightCm == nil ? .onboarding : .patient
            // Keep today's model on refresh; start a new one after midnight or for another user.
            if today?.userId != userId || !Calendar.current.isDateInToday(today?.date ?? .distantPast) {
                today = DayModel(userId: userId, date: Date())
            }
            try await today?.load()
            logsVersion += 1
        } catch {
            if Task.isCancelled { return }  // superseded: the newer state already applies
            startupLog.error("load failed after \(Date().timeIntervalSince(started), format: .fixed(precision: 1))s: \(String(describing: error), privacy: .public)")
            banner = error.localizedDescription
        }
    }
}
