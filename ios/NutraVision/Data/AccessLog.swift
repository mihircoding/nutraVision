import Foundation
import Supabase

/// What a doctor did with a patient's records.
enum AccessAction: String, Codable {
    case list, opened, summary, exported

    var title: String {
        switch self {
        case .list: "Saw your name and warnings in their patient list"
        case .opened: "Opened your records"
        case .summary: "Opened your visit summary"
        case .exported: "Saved a copy of your records"
        }
    }
}

struct AccessLogRow: Decodable, Identifiable, Equatable {
    let id: UUID
    let viewedAt: Date
    let doctorName: String
    let action: AccessAction

    enum CodingKeys: String, CodingKey {
        case id, action
        case viewedAt = "viewed_at"
        case doctorName = "doctor_name"
    }
}

extension Backend {
    private struct AccessReport: Encodable {
        let patient_ids: [UUID]
        let what: AccessAction
    }

    /// Call before showing someone else's records, and show nothing if it throws: a view that can't be recorded
    /// mustn't happen. Does nothing for the user's own records.
    func recordAccess(to patients: [UUID], _ action: AccessAction) async throws {
        let others = patients.filter { $0 != userId }
        guard !others.isEmpty else { return }
        try await run {
            do {
                try await client.rpc("record_access", params: AccessReport(patient_ids: others, what: action)).execute()
            } catch let error as PostgrestError where error.code == "PGRST202" {
                // Migration 0011 hasn't been run yet: there is no record to write to.
            }
        }
    }

    /// The newest views of the signed-in patient's records.
    func accessLog() async throws -> [AccessLogRow] {
        try await run {
            try await client.from("access_log").select().order("viewed_at", ascending: false).limit(200).execute().value
        }
    }
}
