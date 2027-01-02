import Foundation
import NutraCore
import Supabase

/// Blood pressure, blood sugar and symptoms: saved through the offline queue, like the rest of the diary.
extension Backend {
    /// With readings that haven't synced yet, and without a connection from the copy on this iPhone.
    func savedVitals(userId: UUID, from: Date, to: Date) async throws -> [VitalLogRow] {
        try await DiarySync.shared.read(\.vitals, userId: userId, from: from, to: to) {
            try await allRows("vital_logs", by: "measured_at", userId: userId, from: from, to: to)
        }
    }

    func logVital(_ vital: VitalLogRow) async throws {
        try await DiarySync.shared.insert([vital])
        await HealthReadings.shared.save(vital)
    }

    func removeVital(_ vital: VitalLogRow) async throws {
        try await DiarySync.shared.delete(.vitals, ids: [vital.id])
        if let healthId = vital.healthkitUuid {
            HealthReadings.shared.neverImport(healthId, userId: vital.userId)
        } else {
            await HealthReadings.shared.remove(vital.id)
        }
    }

    func savedSymptoms(userId: UUID, from: Date, to: Date) async throws -> [SymptomLogRow] {
        try await DiarySync.shared.read(\.symptoms, userId: userId, from: from, to: to) {
            try await allRows("symptom_logs", by: "logged_at", userId: userId, from: from, to: to)
        }
    }

    func logSymptom(_ symptom: SymptomLogRow) async throws { try await DiarySync.shared.insert([symptom]) }

    func removeSymptom(id: UUID) async throws { try await DiarySync.shared.delete(.symptoms, ids: [id]) }

    // MARK: Apple Health

    /// Throws `notAvailable` until migration 0017 is run.
    func checkHealthReadings() async throws {
        try await run {
            do {
                try await client.from("vital_logs").select().eq("healthkit_uuid", value: "none").limit(1).execute()
            } catch let error as PostgrestError where ["42703", "PGRST204"].contains(error.code ?? "") {
                throw BackendError.notAvailable
            }
        }
    }

    /// The imported readings with these Health ids.
    func importedVitals(userId: UUID, healthkitUuids: [String]) async throws -> [VitalLogRow] {
        var rows: [VitalLogRow] = []
        // In batches: the ids go in the URL, which the server refuses when it gets too long.
        for start in stride(from: 0, to: healthkitUuids.count, by: 100) {
            let batch = Array(healthkitUuids[start..<min(start + 100, healthkitUuids.count)])
            rows += try await run { () async throws -> [VitalLogRow] in
                try await client.from("vital_logs").select().eq("user_id", value: userId)
                    .in("healthkit_uuid", values: batch).execute().value
            }
        }
        return rows
    }

    /// A reading already stored under the same `healthkit_uuid` is left as it is.
    func upsertVitals(_ vitals: [VitalLogRow]) async throws {
        for start in stride(from: 0, to: vitals.count, by: 500) {
            let batch = Array(vitals[start..<min(start + 500, vitals.count)])
            try await run {
                try await client.from("vital_logs")
                    .upsert(batch, onConflict: "user_id,healthkit_uuid", returning: .minimal, ignoreDuplicates: true)
                    .execute()
            }
        }
    }

    func deleteHealthVitals(userId: UUID, healthkitUuids: [String]) async throws {
        for start in stride(from: 0, to: healthkitUuids.count, by: 100) {
            let batch = Array(healthkitUuids[start..<min(start + 100, healthkitUuids.count)])
            try await run {
                try await client.from("vital_logs").delete().eq("user_id", value: userId)
                    .in("healthkit_uuid", values: batch).execute()
            }
        }
    }
}

extension AppModel {
    /// Brings in what is new in Apple Health, if the person turned that on. Screens reload even when it stops halfway:
    /// what came in by then is stored, and the next import goes on from there.
    func importReadings() async throws {
        guard profile?.role == .patient, let userId = Backend.shared.userId, HealthReadings.shared.importsReadings else { return }
        let before = HealthReadings.shared.changes
        defer { if HealthReadings.shared.changes != before { vitalsVersion += 1 } }
        try await HealthReadings.shared.importNew(userId: userId)
    }
}
