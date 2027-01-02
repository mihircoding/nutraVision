import Foundation
import NutraCore
import Supabase

/// Whether the milestones show at all, remembered on this phone like the units.
enum MilestonesSetting {
    static let hiddenKey = "milestones.hidden"
}

private struct LoggedFood: Decodable, Sendable { let logged_at: Date; let source_ref: String? }
private struct TakenReading: Decodable, Sendable { let measured_at: Date }

extension Backend {
    /// Worked out from what is already stored; the server keeps nothing about milestones.
    func milestones(for profile: ProfileRow, now: Date = Date()) async throws -> [Milestone] {
        let id = profile.id
        func days(_ dates: [Date]) -> Int { Set(dates.map { DayKey.key(for: $0) }).count }
        let food: [LoggedFood] = try await oldest("food_logs", by: "logged_at", userId: id, before: now) {
            days($0.map(\.logged_at)) >= Milestone.mostDays(.foodDays)
        }
        // Only the references that start with "recipe:" or "myrecipe:"; the letters around them keep the answer short.
        let recipes: [LoggedFood] = try await allRows("food_logs", by: "source_ref", userId: id, from: "myrecipe", to: "recipf")
        let lately = DayWindow.last(14, before: now)
        let recent = try await self.foodLogs(userId: id, from: lately.start, to: lately.end).loggedDays
        var readings: [TakenReading] = []
        do {
            // All of them, until both milestones are reached: a run can come at any time.
            readings = try await oldest("vital_logs", by: "measured_at", userId: id, before: now) { rows in
                Milestone.all(food: [], recipes: [], readings: rows.map(\.measured_at), intakeIsLow: true, now: now)
                    .filter { $0.kind == .readingsInARow || $0.kind == .readingDays }.allSatisfy { $0.reachedOn != nil }
            }
        } catch BackendError.notAvailable {}  // a server without readings
        return Milestone.all(
            food: food.map(\.logged_at),
            recipes: recipes.compactMap { row in
                guard let ref = row.source_ref, ref.hasPrefix(PlannableDish.recipePrefix) || SavedMealRow.id(ofRef: ref) != nil else { return nil }
                return (at: row.logged_at, id: ref)
            },
            readings: readings.map(\.measured_at), intakeIsLow: profile.intakePlan.isLow(recent), now: now)
    }

    /// Rows from the first one on, page by page until there are `enough`.
    private func oldest<Row: Decodable & Sendable>(_ table: String, by column: String, userId: UUID, before: Date,
                                                   enough: ([Row]) -> Bool) async throws -> [Row] {
        let size = 1000  // the most the server sends at once
        return try await run { () async throws -> [Row] in
            var all: [Row] = []
            while true {
                let page: [Row] = try await client.from(table).select().eq("user_id", value: userId).lt(column, value: before)
                    .order(column).order("id").range(from: all.count, to: all.count + size - 1).execute().value
                all += page
                if page.count < size || enough(all) { return all }
            }
        }
    }
}
