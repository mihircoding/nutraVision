import Foundation
import NutraCore

/// When someone last took over a suggested target, so that the next step waits. Kept on this phone for each account.
enum CalorieCheckMemory {
    private static func key(_ userId: UUID) -> String { "calorieCheck.changed.\(userId.uuidString)" }

    static func changedAt(_ userId: UUID) -> Date? { UserDefaults.standard.object(forKey: key(userId)) as? Date }
    static func remember(_ userId: UUID) { UserDefaults.standard.set(Date(), forKey: key(userId)) }
    static func forget(_ userId: UUID) { UserDefaults.standard.removeObject(forKey: key(userId)) }
}

extension Backend {
    /// The same weeks as the weight plan, so both show the same numbers.
    func calorieCheck(for profile: ProfileRow, now: Date = Date()) async throws -> CalorieCheck {
        let window = DayWindow.last(WeightTrend.paceDays, before: now)
        let weightsFrom = DayWindow.last(90, before: now).start
        let weights = try await self.weights(userId: profile.id, from: weightsFrom, to: Backend.dayInterval(now).end)
        let logs = try await self.foodLogs(userId: profile.id, from: window.start, to: window.end)
        let workouts = profile.addExerciseKcal ? try await self.workouts(userId: profile.id, from: window.start, to: window.end) : []
        let plan = WeightPlanAnalysis.Input(weighIns: weights.map(\.weighIn), goalKg: profile.goalWeightKg,
                                            plannedKgPerWeek: profile.plannedKgPerWeek, stats: profile.bodyStats,
                                            conditions: profile.conditions, days: logs.loggedDays, plan: profile.intakePlan)
        let exercise = workouts.reduce(0) { $0 + $1.kcal } / Double(window.days)
        return CalorieCheck(.init(plan: plan, targetKcal: profile.targets.kcal, setByDoctor: profile.targetsSource == .doctor,
                                  hasFluidLimit: profile.fluidLimitMl != nil, addedExerciseKcal: exercise,
                                  changedAt: CalorieCheckMemory.changedAt(profile.id)), now: now)
    }
}

extension AppModel {
    /// Only after the person chose it. `old` is the target the check looked at: one that changed since, above all one a
    /// doctor just set, is left alone.
    func useCheckedTarget(_ kcal: Double, insteadOf old: Double) async throws {
        guard let id = profile?.id else { return }
        var current = try await Backend.shared.currentProfile(id: id)
        guard current.targetsSource != .doctor, abs(current.targets.kcal - old) < 0.5 else {
            if profile?.id == id { profile = current }
            throw BackendError.message("Your targets changed in the meantime, so nothing was saved. Here is the check with the new ones.")
        }
        current.targets.setKcalKeepingPercents(kcal)
        for macro in Macro.allCases { current.targets.set(macro.path, to: current.targets[keyPath: macro.path].rounded()) }
        current.targetsSource = .custom
        try await saveProfile(current)
        CalorieCheckMemory.remember(id)
    }
}
