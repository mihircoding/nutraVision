import Foundation
import NutraCore
import Supabase

// Fasts, water settings and body measurements: supabase/migrations/0015_fasting_water_measurements.sql.

/// Private: no doctor can read it.
struct FastRow: Codable, Identifiable, Equatable {
    var id = UUID()
    var userId: UUID
    var startedAt: Date
    var plan: FastingPlan
    /// Nil while it runs, and when it ran to its planned end.
    var endedAt: Date?

    var span: FastingSpan { FastingSpan(start: startedAt, plan: plan, stoppedAt: endedAt) }

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case startedAt = "started_at"
        case plan = "fast_hours"
        case endedAt = "ended_at"
    }
}

struct WaterSettingsRow: Codable, Equatable {
    var userId: UUID
    var goalMl: Int?
    var sizesMl: [Int]

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case goalMl = "goal_ml"
        case sizesMl = "sizes_ml"
    }
}

/// Centimeters, or percent for body fat. Doctors the patient accepted can read them.
struct BodyMeasurementRow: Codable, Identifiable, Equatable {
    var id = UUID()
    var userId: UUID
    var measuredAt: Date
    var kind: MeasurementKind
    var value: Double

    enum CodingKeys: String, CodingKey {
        case id, kind, value
        case userId = "user_id"
        case measuredAt = "measured_at"
    }
}

extension FastRow: RetryableEntry {
    var entryDate: Date? { get { startedAt } set { startedAt = newValue ?? startedAt } }
}
extension BodyMeasurementRow: RetryableEntry {
    var entryDate: Date? { get { measuredAt } set { measuredAt = newValue ?? measuredAt } }
}

@MainActor private let fastRetries = RetryMemory<FastRow>()
@MainActor private let measurementRetries = RetryMemory<BodyMeasurementRow>()

extension Backend {
    /// All or none. A retry goes out with the ids of the first attempt, whose reply may have been all that got lost.
    private func saveOnce<Row: RetryableEntry & Encodable & Sendable>(
        _ rows: [Row], into table: String, retries: RetryMemory<Row>
    ) async throws -> [Row] {
        let (sent, isRetry) = retries.attempt(rows)
        try await run {
            do {
                try await client.from(table).insert(sent).execute()
            } catch let error as PostgrestError where isRetry && error.code == "23505" {}
        }
        retries.succeeded()
        return sent
    }

    // MARK: Fasts

    /// Newest first.
    func fasts(userId: UUID) async throws -> [FastRow] {
        try await run {
            try await client.from("fasts").select().eq("user_id", value: userId)
                .order("started_at", ascending: false).limit(100).execute().value
        }
    }

    func insertFast(_ fast: FastRow) async throws -> FastRow {
        try await saveOnce([fast], into: "fasts", retries: fastRetries)[0]
    }

    func setFastStart(id: UUID, _ start: Date) async throws {
        try await run { try await client.from("fasts").update(["started_at": start]).eq("id", value: id).execute() }
    }

    func setFastEnd(id: UUID, _ end: Date) async throws {
        try await run { try await client.from("fasts").update(["ended_at": end]).eq("id", value: id).execute() }
    }

    func deleteFast(id: UUID) async throws {
        try await run { try await client.from("fasts").delete().eq("id", value: id).execute() }
    }

    // MARK: Water settings

    func waterSettings(userId: UUID) async throws -> WaterSettingsRow? {
        let rows: [WaterSettingsRow] = try await run {
            try await client.from("water_settings").select().eq("user_id", value: userId).execute().value
        }
        return rows.first
    }

    func saveWaterSettings(_ row: WaterSettingsRow) async throws {
        try await run {
            let edit: [String: AnyJSON] = ["goal_ml": row.goalMl.map(AnyJSON.integer) ?? .null,
                                           "sizes_ml": .array(row.sizesMl.map(AnyJSON.integer))]
            let updated: [WaterSettingsRow] = try await client.from("water_settings").update(edit)
                .eq("user_id", value: row.userId).execute().value
            if updated.isEmpty { try await client.from("water_settings").insert(row).execute() }
        }
    }

    // MARK: Body measurements

    /// Oldest first.
    func measurements(userId: UUID, from: Date, to: Date) async throws -> [BodyMeasurementRow] {
        // Newest first on the wire: the server sends at most 1000 rows.
        let rows: [BodyMeasurementRow] = try await run {
            try await client.from("body_measurements").select().eq("user_id", value: userId)
                .gte("measured_at", value: from).lt("measured_at", value: to)
                .order("measured_at", ascending: false).execute().value
        }
        return rows.reversed()
    }

    func insertMeasurements(_ rows: [BodyMeasurementRow]) async throws {
        guard !rows.isEmpty else { return }
        _ = try await saveOnce(rows, into: "body_measurements", retries: measurementRetries)
    }

    func deleteMeasurement(id: UUID) async throws {
        try await run { try await client.from("body_measurements").delete().eq("id", value: id).execute() }
    }
}

extension ProfileRow {
    /// Whether menus may point to the tool. The screen itself also looks at recent weights and food.
    func offers(_ tool: BodyTool) -> Bool {
        let block = BodyToolBlock.find(for: tool, stats: bodyStats, conditions: conditions)
        return block == nil || block == .profileIncomplete  // that one the person can put right
    }
}

extension AppModel {
    /// Why the signed-in person isn't offered the tool; nil when they are.
    func block(for tool: BodyTool, now: Date = Date()) async throws -> BodyToolBlock? {
        guard let profile else { return .profileIncomplete }
        if let block = BodyToolBlock.find(for: tool, stats: profile.bodyStats, conditions: profile.conditions, now: now) { return block }
        let weightWindow = DayWindow.last(90, before: now)
        let food = DayWindow.last(WeightTrend.paceDays, before: now)
        let weights = try await Backend.shared.weights(userId: profile.id, from: weightWindow.start, to: Backend.dayInterval(now).end)
        let logs = try await Backend.shared.foodLogs(userId: profile.id, from: food.start, to: food.end)
        let analysis = WeightPlanAnalysis(.init(weighIns: weights.map(\.weighIn), goalKg: profile.goalWeightKg,
                                                plannedKgPerWeek: profile.plannedKgPerWeek, stats: profile.bodyStats,
                                                conditions: profile.conditions, days: logs.loggedDays, plan: profile.intakePlan),
                                          now: now)
        return BodyToolBlock.find(for: tool, stats: profile.bodyStats, conditions: profile.conditions,
                                  cautions: analysis.cautions, now: now)
    }
}
