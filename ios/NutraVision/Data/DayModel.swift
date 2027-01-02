import Foundation
import NutraCore
import Observation

/// One local day (midnight to midnight) of a user's food logs and workouts.
@Observable
@MainActor
final class DayModel {
    let userId: UUID
    var date: Date
    var logs: [FoodLogRow] = []
    var workouts: [WorkoutRow] = []
    /// False until this day's rows arrive: until then a total of 0 means "unknown", so show "–".
    var loaded = false
    /// The newest load wins: an older one finishing late could drop an entry saved in between.
    @ObservationIgnored private var newestLoad = 0

    var consumed: Nutrients { logs.map(\.total).sum() }
    var exerciseKcal: Double { workouts.reduce(0) { $0 + $1.kcal } }

    init(userId: UUID, date: Date) {
        self.userId = userId
        self.date = date
    }

    /// What this iPhone knows of the day, until the server answers.
    func showSavedCopy() {
        let day = Backend.dayInterval(date)
        guard !loaded, DiarySync.shared.knows(userId),
              let logs = DiarySync.shared.known(\.food, from: day.start, to: day.end),
              let workouts = DiarySync.shared.known(\.workouts, from: day.start, to: day.end) else { return }
        self.logs = logs
        self.workouts = workouts
        loaded = true
    }

    func load() async throws {
        showSavedCopy()
        let day = Backend.dayInterval(date)
        newestLoad += 1
        let ticket = newestLoad
        let logs = try await Backend.shared.foodLogs(userId: userId, from: day.start, to: day.end)
        let workouts = try await Backend.shared.workouts(userId: userId, from: day.start, to: day.end)
        try await Backend.shared.requireAccess(to: userId)
        // The diary moved on to another day meanwhile: these belong to the old one.
        guard ticket == newestLoad, Backend.dayInterval(date) == day else { return }
        self.logs = logs
        self.workouts = workouts
        loaded = true
    }
}

import SwiftUI

extension EnvironmentValues {
    /// The diary day food is being added to when it isn't today, so verdicts judge against that day's totals.
    @Entry var logDay: DayModel? = nil
}
