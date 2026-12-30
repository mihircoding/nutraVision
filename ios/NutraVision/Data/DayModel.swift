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

    var consumed: Nutrients { logs.map(\.total).sum() }
    var exerciseKcal: Double { workouts.reduce(0) { $0 + $1.kcal } }

    init(userId: UUID, date: Date) {
        self.userId = userId
        self.date = date
    }

    func load() async throws {
        let day = Backend.dayInterval(date)
        let logs = try await Backend.shared.foodLogs(userId: userId, from: day.start, to: day.end)
        let workouts = try await Backend.shared.workouts(userId: userId, from: day.start, to: day.end)
        // The diary moved on to another day meanwhile: these belong to the old one.
        guard Backend.dayInterval(date) == day else { return }
        self.logs = logs
        self.workouts = workouts
    }
}

import SwiftUI

extension EnvironmentValues {
    /// The diary day food is being added to when it isn't today, so verdicts judge against that day's totals.
    @Entry var logDay: DayModel? = nil
}
