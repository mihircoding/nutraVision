import Foundation
import NutraCore
import Supabase

extension ProfileRow {
    var goalOwner: GoalOwner {
        GoalOwner(targetKcal: targets.kcal, setByDoctor: targetsSource == .doctor, stats: bodyStats, conditions: conditions,
                  goalKg: goalWeightKg, weeklyRateKg: weeklyRateKg)
    }

    /// The calorie goal of each weekday. For many days at once, keep this rather than asking `goalKcal` for each.
    var dayGoals: DayGoals {
        goalSettings.higherDays == nil ? DayGoals(everyDay: targets.kcal) : goalOwner.goals(goalSettings.higherDays)
    }

    /// The one definition of a day's calorie goal: that weekday's, plus its exercise when the person adds it back.
    /// Every screen uses it, for a doctor's patient too, or the ring and the calendar would disagree.
    func goalKcal(on date: Date, exerciseKcal: Double = 0) -> Double {
        goalKcal(on: date, exerciseKcal: exerciseKcal, goals: dayGoals)
    }

    func goalKcal(on date: Date, exerciseKcal: Double, goals: DayGoals) -> Double {
        goals.kcal(on: date) + (addExerciseKcal ? exerciseKcal : 0)
    }

    /// "Higher on Monday and Thursday"; nil when every day has the same goal.
    var higherDaysText: String? {
        guard dayGoals.varies, let days = goalSettings.higherDays?.days else { return nil }
        let names = WeekdayNames.inOrder.filter { days.contains($0.number) }.map(\.name)
        return "Higher on \(names.formatted(.list(type: .and)))"
    }

    /// Reasons not to show goals that could push someone to eat less.
    func planCautions(weighIns: [WeighIn], days: [LoggedDay], now: Date) -> [WeightPlanAnalysis.Caution] {
        WeightPlanAnalysis(.init(weighIns: weighIns, goalKg: goalWeightKg, plannedKgPerWeek: plannedKgPerWeek, stats: bodyStats,
                                 conditions: conditions, days: days, plan: intakePlan), now: now).cautions
    }
}

/// Weekdays as `Calendar` numbers them, starting with the one the reader's week starts on.
enum WeekdayNames {
    static var inOrder: [(number: Int, name: String)] {
        let calendar = Calendar.current
        return (0..<7).map { offset in
            let number = (calendar.firstWeekday - 1 + offset) % 7 + 1
            return (number: number, name: calendar.weekdaySymbols[number - 1])
        }
    }
}

/// How numbers are shown, remembered on this phone like the units.
enum MacroDisplay {
    static let percentKey = "macros.percent"
    static let netCarbsKey = "carbs.net"
}

/// The dashboard someone arranged, kept on this phone for each account.
enum DashboardLayout {
    static func key(_ userId: UUID?) -> String { "dashboard.cards.\(userId?.uuidString ?? "")" }

    /// When the account is deleted: the cards hint at someone's conditions. What the calorie check kept goes too.
    static func forget(_ userId: UUID) {
        UserDefaults.standard.removeObject(forKey: key(userId))
        CalorieCheckMemory.forget(userId)
    }
}

extension Backend {
    static let noGoalSettings = "This feature isn't available on the server yet. Please try again later."

    /// Only this column: a profile save sends every other one, and could undo what a doctor just set.
    func saveGoalSettings(_ settings: GoalSettings, userId: UUID) async throws {
        try await run {
            do {
                try await client.from("profiles").update(["goal_settings": settings]).eq("id", value: userId).execute()
            } catch let error as PostgrestError where error.code == "PGRST204" || error.code == "42703" {
                throw BackendError.message(Self.noGoalSettings)  // migration 0016 hasn't been run
            }
        }
    }
}

extension AppModel {
    /// Changes one part of the newest saved settings, so the other part survives an edit on another phone.
    func changeGoalSettings(_ change: (inout GoalSettings) -> Void) async throws {
        guard let id = profile?.id else { return }
        var current = try await Backend.shared.currentProfile(id: id)
        guard current.backendHasGoalSettings else { throw BackendError.message(Backend.noGoalSettings) }
        change(&current.goalSettings)
        try await Backend.shared.saveGoalSettings(current.goalSettings, userId: id)
        guard profile?.id == id else { return }  // signed out meanwhile
        DiarySync.shared.keep(current)
        profile = current
    }
}
