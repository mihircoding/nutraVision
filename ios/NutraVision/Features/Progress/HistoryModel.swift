import Foundation
import NutraCore
import Observation
import Supabase

enum HistoryKind: String, CaseIterable, Identifiable {
    case meals = "Meals", workouts = "Workouts", weight = "Weight", vitals = "Vitals", symptoms = "Symptoms"
    var id: String { rawValue }
}

enum HistoryItem: Identifiable {
    /// The foods of one meal, oldest first.
    case meal(Meal, [FoodLogRow])
    case workout(WorkoutRow)
    case weight(WeightLogRow)
    case vital(VitalLogRow)
    case symptoms(SymptomLogRow)

    var id: UUID {
        switch self {
        case .meal(_, let foods): return foods[0].id
        case .workout(let row): return row.id
        case .weight(let row): return row.id
        case .vital(let row): return row.id
        case .symptoms(let row): return row.id
        }
    }

    var date: Date {
        switch self {
        case .meal(_, let foods): return foods[0].loggedAt
        case .workout(let row): return row.startedAt
        case .weight(let row): return row.measuredAt
        case .vital(let row): return row.measuredAt
        case .symptoms(let row): return row.loggedAt
        }
    }
}

/// Everything logged, newest day first, fetched two weeks at a time.
@Observable
@MainActor
final class HistoryModel {
    private(set) var days: [HistoryDay<HistoryItem>] = []
    private(set) var reachedEnd = false
    private(set) var error: String?
    /// Everything from here on is loaded.
    @ObservationIgnored private var loadedFrom: Date?
    /// A new filter or a refresh makes the answers still on their way worthless.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var loading = false

    private static let pageDays = 14

    func restart() {
        generation += 1
        loading = false
        days = []
        loadedFrom = nil
        reachedEnd = false
        error = nil
    }

    func loadOlder(userId: UUID, kind: HistoryKind?) async {
        guard !loading, !reachedEnd else { return }
        loading = true
        error = nil
        let ticket = generation
        do {
            let kinds = kind.map { [$0] } ?? HistoryKind.allCases
            // Nothing dated after today: meals can be planned ahead in the diary.
            let before = loadedFrom ?? Backend.dayInterval(Date()).end
            var newest: Date?
            for kind in kinds {
                if let date = try await Backend.shared.newestEntry(kind, userId: userId, before: before) {
                    newest = max(newest ?? date, date)
                }
            }
            var page: DayWindow?
            var items: [HistoryItem] = []
            if let newest {
                let window = DayWindow.page(endingOn: newest, days: Self.pageDays)
                for kind in kinds {
                    items += try await Backend.shared.history(kind, userId: userId, from: window.start, to: window.end)
                }
                page = window
            }
            // Before anything is shown or called the end: without access every list is simply empty.
            try await Backend.shared.requireAccess(to: userId)
            guard ticket == generation else { return }
            if let page {
                days += HistoryDay.group(items) { $0.date }
                loadedFrom = page.start
            } else {
                reachedEnd = true
            }
        } catch {
            guard ticket == generation else { return }
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
        loading = false
    }
}

extension Backend {
    /// When the last entry of this kind before `date` was; nil when there is none.
    fileprivate func newestEntry(_ kind: HistoryKind, userId: UUID, before date: Date) async throws -> Date? {
        switch kind {
        case .meals:
            let rows: [FoodLogRow] = try await newest("food_logs", by: "logged_at", userId: userId, before: date)
            return rows.first?.loggedAt
        case .workouts:
            let rows: [WorkoutRow] = try await newest("workouts", by: "started_at", userId: userId, before: date)
            return rows.first?.startedAt
        case .weight:
            let rows: [WeightLogRow] = try await newest("weight_logs", by: "measured_at", userId: userId, before: date)
            return rows.first?.measuredAt
        case .vitals:
            let rows: [VitalLogRow] = try await newest("vital_logs", by: "measured_at", userId: userId, before: date)
            return rows.first?.measuredAt
        case .symptoms:
            let rows: [SymptomLogRow] = try await newest("symptom_logs", by: "logged_at", userId: userId, before: date)
            return rows.first?.loggedAt
        }
    }

    private func newest<Row: Decodable & Sendable>(_ table: String, by column: String, userId: UUID,
                                                   before date: Date) async throws -> [Row] {
        try await run { () async throws -> [Row] in
            try await client.from(table).select().eq("user_id", value: userId).lt(column, value: date)
                .order(column, ascending: false).limit(1).execute().value
        }
    }

    fileprivate func history(_ kind: HistoryKind, userId: UUID, from: Date, to: Date) async throws -> [HistoryItem] {
        switch kind {
        case .meals:
            let logs = try await foodLogs(userId: userId, from: from, to: to)
            let days = Dictionary(grouping: logs) { Calendar.current.startOfDay(for: $0.loggedAt) }
            return days.values.flatMap { foods in
                Dictionary(grouping: foods, by: \.meal).map { HistoryItem.meal($0.key, $0.value) }
            }
        case .workouts: return try await workouts(userId: userId, from: from, to: to).map(HistoryItem.workout)
        case .weight: return try await weights(userId: userId, from: from, to: to).map(HistoryItem.weight)
        case .vitals: return try await vitals(userId: userId, from: from, to: to).map(HistoryItem.vital)
        case .symptoms: return try await symptoms(userId: userId, from: from, to: to).map(HistoryItem.symptoms)
        }
    }
}
