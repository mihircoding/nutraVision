import Foundation
import NutraCore
import Supabase

enum BackendError: LocalizedError {
    /// The server's own words: an Edge Function's `{error}`, a Postgres exception or an auth failure.
    case message(String)
    /// The table is from a migration the server doesn't have yet.
    case notAvailable

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .notAvailable: return "This feature isn't available on the server yet. Please try again later."
        }
    }
}

/// One async method per Supabase operation. Row-level security decides what the signed-in user may touch;
/// updates to diet_plans, care_links and recommendations send only the columns the database grants.
@MainActor
final class Backend {
    static let shared = Backend()

    let client = SupabaseClient(
        supabaseURL: Config.supabaseURL,
        supabaseKey: Config.supabaseAnonKey,
        options: Backend.clientOptions
    )

    // Emit the stored session at launch, even offline; requests refresh an expired token themselves.
    nonisolated private static var clientOptions: SupabaseClientOptions {
        #if DEBUG
        // Debug builds log Supabase requests to the unified log (tokens and passwords are redacted).
        .init(auth: .init(emitLocalSessionAsInitialSession: true), global: .init(logger: OSLogSupabaseLogger()))
        #else
        .init(auth: .init(emitLocalSessionAsInitialSession: true))
        #endif
    }

    private init() {}

    var userId: UUID? { client.auth.currentUser?.id }

    /// Local midnight to midnight.
    static func dayInterval(_ date: Date) -> DateInterval {
        Calendar.current.dateInterval(of: .day, for: date) ?? DateInterval(start: date, duration: 86_400)
    }

    // MARK: Auth

    /// `full_name` and `role` become the new profile through the `handle_new_user` trigger.
    /// A doctor's specialty and license travel with the account, so they survive a lost connection or an
    /// email confirmation; `AppModel` copies them to the profile on the first load (`signUpCredentials`).
    func signUp(email: String, password: String, fullName: String, role: Role,
                specialty: String? = nil, license: String? = nil) async throws {
        var data: [String: AnyJSON] = ["full_name": .string(fullName), "role": .string(role.rawValue)]
        if let specialty { data["specialty"] = .string(specialty) }
        if let license { data["license_number"] = .string(license) }
        let metadata = data
        try await run { try await client.auth.signUp(email: email, password: password, data: metadata) }
    }

    var signUpCredentials: (specialty: String, license: String)? {
        let data = client.auth.currentUser?.userMetadata
        guard let license = data?["license_number"]?.stringValue, !license.isEmpty else { return nil }
        return (data?["specialty"]?.stringValue ?? "", license)
    }

    func signIn(email: String, password: String) async throws {
        try await run { try await client.auth.signIn(email: email, password: password) }
    }

    /// The person asked to sign out, rather than the server ending the session. Cleared by `AppModel`.
    var isSigningOut = false

    func signOut() async throws {
        isSigningOut = userId != nil  // without a session there is no event that clears it
        DailyReminder.removeAll()  // or the next person on this phone gets them, and a doctor has no screen to stop them
        try await run { try await client.auth.signOut() }
    }

    // MARK: Password reset

    /// Where the reset email's link sends the user: back into the app (handled by `RegistrationView`).
    /// Must be listed under Authentication › URL Configuration › Redirect URLs in Supabase.
    static let passwordResetURL = URL(string: "nutravision://auth/reset")!

    static func isPasswordResetLink(_ url: URL) -> Bool {
        url.scheme == passwordResetURL.scheme && url.host == passwordResetURL.host && url.path == passwordResetURL.path
    }

    func sendPasswordReset(email: String) async throws {
        try await run { try await client.auth.resetPasswordForEmail(email, redirectTo: Self.passwordResetURL) }
    }

    /// Signs in with the one-time code in the reset link, so the new password can be saved.
    func openPasswordResetLink(_ url: URL) async throws {
        try await run { _ = try await client.auth.session(from: url) }
    }

    func setPassword(_ password: String) async throws {
        try await run { _ = try await client.auth.update(user: UserAttributes(password: password)) }
    }

    /// Deletes the signed-in user and, through cascades, everything they own (`delete_my_account`),
    /// then drops the session on this device. The server no longer knows the session, so a failure
    /// telling it about the sign-out is expected and ignored.
    func deleteAccount() async throws {
        let deletedId = userId
        try await run { try await client.rpc("delete_my_account").execute() }
        isSigningOut = true
        if let deletedId { ProgressPhotoStore.forget(userId: deletedId) }
        if let deletedId { DashboardLayout.forget(deletedId) }
        DailyReminder.removeAll()  // before the sign-out: that shows the welcome screen, then waits on the network
        try? await client.auth.signOut(scope: .local)
    }

    // MARK: Profiles

    /// False until migration 0010 is run. Sending its columns before that would make every food entry fail.
    private(set) var hasMinerals = true

    /// Without a connection, a patient's own profile comes from the copy on this iPhone, marked by `savedCopy`.
    func profile(id: UUID) async throws -> ProfileRow {
        do {
            if id == userId, DiarySync.shared.hasNoNetwork { throw URLError(.notConnectedToInternet) }  // no need to wait for it
            return try await currentProfile(id: id)
        } catch where error.isNoConnection {
            guard id == userId, let saved = DiarySync.shared.savedProfile(userId: id) else { throw error }
            DiarySync.shared.lostConnection()
            hasMinerals = saved.backendHasMinerals
            return saved
        }
    }

    /// The profile as the server has it now, never a copy.
    func currentProfile(id: UUID) async throws -> ProfileRow {
        let profile: ProfileRow = try await run {
            try await client.from("profiles").select().eq("id", value: id).single().execute().value
        }
        if id == userId {
            hasMinerals = profile.backendHasMinerals
            DiarySync.shared.keep(profile)
        }
        return profile
    }

    func profiles(ids: [UUID]) async throws -> [ProfileRow] {
        // In batches: the ids go in the URL, which the server refuses when it gets too long.
        var all: [ProfileRow] = []
        for start in stride(from: 0, to: ids.count, by: 100) {
            let batch = Array(ids[start..<min(start + 100, ids.count)])
            all += try await run { () async throws -> [ProfileRow] in
                try await client.from("profiles").select().in("id", values: batch).execute().value
            }
        }
        return all
    }

    /// Call after reading someone else's rows: a doctor whose access has ended gets empty lists, not an error, and
    /// those would read as "nothing logged". Returns their current profile, or nil for the user's own.
    @discardableResult
    func requireAccess(to userId: UUID) async throws -> ProfileRow? {
        guard userId != self.userId else { return nil }
        guard let profile = try await profiles(ids: [userId]).first else {
            throw BackendError.message("This patient no longer shares their records with you.")
        }
        return profile
    }

    func updateProfile(_ profile: ProfileRow) async throws {
        try await run { try await client.from("profiles").update(profile).eq("id", value: profile.id).execute() }
        if profile.id == userId { DiarySync.shared.keep(profile) }
    }

    // MARK: Food logs

    func foodLogs(userId: UUID, day: Date) async throws -> [FoodLogRow] {
        let range = Self.dayInterval(day)
        return try await foodLogs(userId: userId, from: range.start, to: range.end)
    }

    /// PostgREST returns at most 1000 rows per request, so longer ranges are fetched page by page.
    private static let pageSize = 1000

    /// A person's rows with `from <= column < to`, oldest first (ties by id so pages never overlap or skip).
    func allRows<Row: Decodable & Sendable>(_ table: String, by column: String, userId: UUID,
                                            from: any PostgrestFilterValue, to: any PostgrestFilterValue) async throws -> [Row] {
        try await allRows(table, by: column, userIds: [userId], from: from, to: to)
    }

    /// The same for several people at once, in one list. Few enough that their ids fit in the URL.
    func allRows<Row: Decodable & Sendable>(_ table: String, by column: String, userIds: [UUID],
                                            from: any PostgrestFilterValue, to: any PostgrestFilterValue) async throws -> [Row] {
        guard !userIds.isEmpty else { return [] }
        return try await run { () async throws -> [Row] in
            var all: [Row] = []
            while true {
                let page: [Row] = try await client.from(table).select().in("user_id", values: userIds)
                    .gte(column, value: from).lt(column, value: to)
                    .order(column).order("id")
                    .range(from: all.count, to: all.count + Self.pageSize - 1).execute().value
                all += page
                if page.count < Self.pageSize { return all }
            }
        }
    }

    func foodLogs(userId: UUID, from: Date, to: Date) async throws -> [FoodLogRow] {
        try await DiarySync.shared.read(\.food, userId: userId, from: from, to: to) {
            try await allRows("food_logs", by: "logged_at", userId: userId, from: from, to: to)
        }
    }

    /// Saves the rows, or keeps them to send later when there is no connection (`DiarySync`). Throws only when the
    /// server refuses them.
    @discardableResult
    func insertFoodLogs(_ logs: [FoodLogRow]) async throws -> [FoodLogRow] {
        try await DiarySync.shared.insert(logs)
        return logs
    }

    func updateFoodLog(_ log: FoodLogRow) async throws { try await DiarySync.shared.update([log]) }

    func deleteFoodLog(id: UUID) async throws { try await DiarySync.shared.delete(.food, ids: [id]) }

    // MARK: Custom foods

    /// The signed-in user's own foods whose name contains `query`. Row-level security alone would do, but without the
    /// filter the database checks its rules against everyone's foods, slower with every new user.
    /// Matched here, not on the server: a filter would put the search words in the URL, and so in the server's logs.
    func customFoods(matching query: String) async throws -> [CustomFoodRow] {
        guard let userId else { return [] }
        let foods: [CustomFoodRow] = try await DiarySync.shared.readCustomFoods {
            try await run { () async throws -> [CustomFoodRow] in
                var all: [CustomFoodRow] = []
                while true {
                    let page: [CustomFoodRow] = try await client.from("custom_foods").select().eq("user_id", value: userId)
                        .order("name").order("id")
                        .range(from: all.count, to: all.count + Self.pageSize - 1).execute().value
                    all += page
                    if page.count < Self.pageSize { return all }
                }
            }
        }
        return query.isEmpty ? foods : foods.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    @discardableResult
    func insertCustomFood(_ food: CustomFoodRow) async throws -> CustomFoodRow {
        var row = food
        row.sendsMinerals = hasMinerals
        return try await insertOnce([row], into: "custom_foods", retries: customFoodRetries)[0]
    }

    /// Logged entries keep their own copy of the nutrients, so deleting a custom food leaves the diary as it is.
    func deleteCustomFood(id: UUID) async throws {
        try await run { try await client.from("custom_foods").delete().eq("id", value: id).execute() }
    }

    // MARK: Edge Functions

    func searchFoods(query: String) async throws -> [FoodItem] {
        try await DiarySync.shared.search(query) {
            try await run {
                let response: FoodItems = try await client.functions.invoke("food-search", options: .init(body: ["query": query]))
                return response.items
            }
        }
    }

    func lookupBarcode(_ code: String) async throws -> [FoodItem] {
        try await DiarySync.shared.barcode(code) {
            try await run {
                let response: FoodItems = try await client.functions.invoke("food-search", options: .init(body: ["barcode": code]))
                return response.items
            }
        }
    }

    func analyzePhoto(jpeg: Data) async throws -> AnalyzeResult {
        try await run {
            try await client.functions.invoke("analyze-food", options: .init(body: [
                "image_base64": jpeg.base64EncodedString(),
                "media_type": "image/jpeg",
            ]))
        }
    }

    private struct FoodItems: Decodable { let items: [FoodItem] }

    // MARK: Workouts

    func workouts(userId: UUID, from: Date, to: Date) async throws -> [WorkoutRow] {
        try await DiarySync.shared.read(\.workouts, userId: userId, from: from, to: to) {
            try await allRows("workouts", by: "started_at", userId: userId, from: from, to: to)
        }
    }

    @discardableResult
    func insertWorkout(_ workout: WorkoutRow) async throws -> WorkoutRow {
        try await DiarySync.shared.insert([workout])
        return workout
    }

    /// Apple Health imports: a workout already stored under the same `healthkit_uuid` is left as it is.
    func upsertWorkouts(_ workouts: [WorkoutRow]) async throws {
        // In batches: the first import can hold years of Apple Watch workouts, too much for one request.
        for start in stride(from: 0, to: workouts.count, by: 500) {
            let batch = Array(workouts[start..<min(start + 500, workouts.count)])
            try await run {
                try await client.from("workouts")
                    .upsert(batch, onConflict: "user_id,healthkit_uuid", returning: .minimal, ignoreDuplicates: true)
                    .execute()
            }
        }
    }

    func deleteWorkout(id: UUID) async throws {
        try await DiarySync.shared.delete(.workouts, ids: [id])
    }

    /// Apple Health deletions: removes the rows imported from these Health samples.
    func deleteHealthWorkouts(userId: UUID, healthkitUuids: [String]) async throws {
        // In batches: the ids go in the URL, which the server refuses when it gets too long.
        for start in stride(from: 0, to: healthkitUuids.count, by: 100) {
            let batch = Array(healthkitUuids[start..<min(start + 100, healthkitUuids.count)])
            try await run {
                try await client.from("workouts").delete().eq("user_id", value: userId)
                    .in("healthkit_uuid", values: batch).execute()
            }
        }
    }

    // MARK: Weights

    func weights(userId: UUID, from: Date, to: Date) async throws -> [WeightLogRow] {
        try await DiarySync.shared.read(\.weights, userId: userId, from: from, to: to) {
            try await allRows("weight_logs", by: "measured_at", userId: userId, from: from, to: to)
        }
    }

    /// The most recent weigh-in, if any.
    func latestWeight(userId: UUID) async throws -> WeightLogRow? {
        let rows: [WeightLogRow] = try await DiarySync.shared.readNewest(\.weights, userId: userId) {
            try await run {
                // A few, as the newest may be one whose deletion is still waiting to sync.
                try await client.from("weight_logs").select().eq("user_id", value: userId)
                    .order("measured_at", ascending: false).limit(20).execute().value
            }
        }
        return rows.first
    }

    /// Apple Health deletions: removes the rows imported from these Health samples.
    func deleteHealthWeights(userId: UUID, healthkitUuids: [String]) async throws {
        // In batches: the ids go in the URL, which the server refuses when it gets too long.
        for start in stride(from: 0, to: healthkitUuids.count, by: 100) {
            let batch = Array(healthkitUuids[start..<min(start + 100, healthkitUuids.count)])
            try await run {
                try await client.from("weight_logs").delete().eq("user_id", value: userId)
                    .in("healthkit_uuid", values: batch).execute()
            }
        }
    }

    @discardableResult
    func insertWeight(_ weight: WeightLogRow) async throws -> WeightLogRow {
        try await DiarySync.shared.insert([weight])
        return weight
    }

    func deleteWeight(id: UUID) async throws {
        try await DiarySync.shared.delete(.weights, ids: [id])
    }

    /// Apple Health imports: a weight already stored under the same `healthkit_uuid` is left as it is.
    func upsertWeights(_ weights: [WeightLogRow]) async throws {
        for start in stride(from: 0, to: weights.count, by: 500) {
            let batch = Array(weights[start..<min(start + 500, weights.count)])
            try await run {
                try await client.from("weight_logs")
                    .upsert(batch, onConflict: "user_id,healthkit_uuid", returning: .minimal, ignoreDuplicates: true)
                    .execute()
            }
        }
    }

    // MARK: Vitals and fluids

    func vitals(userId: UUID, from: Date, to: Date) async throws -> [VitalLogRow] {
        try await allRows("vital_logs", by: "measured_at", userId: userId, from: from, to: to)
    }

    @discardableResult
    func insertVital(_ vital: VitalLogRow) async throws -> VitalLogRow {
        try await insertOnce([vital], into: "vital_logs", retries: vitalRetries)[0]
    }

    func deleteVital(id: UUID) async throws {
        try await run { try await client.from("vital_logs").delete().eq("id", value: id).execute() }
    }

    func fluids(userId: UUID, from: Date, to: Date) async throws -> [FluidLogRow] {
        try await DiarySync.shared.read(\.fluids, userId: userId, from: from, to: to) {
            try await allRows("fluid_logs", by: "logged_at", userId: userId, from: from, to: to)
        }
    }

    @discardableResult
    func insertFluid(_ fluid: FluidLogRow) async throws -> FluidLogRow {
        try await DiarySync.shared.insert([fluid])
        return fluid
    }

    /// The unsaved drink was given up. Nothing to forget: what the server refused is no longer kept.
    func forgetUnsavedFluid() {}

    func deleteFluid(id: UUID) async throws {
        try await DiarySync.shared.delete(.fluids, ids: [id])
    }

    // MARK: Symptom diary

    func symptoms(userId: UUID, from: Date, to: Date) async throws -> [SymptomLogRow] {
        try await allRows("symptom_logs", by: "logged_at", userId: userId, from: from, to: to)
    }

    @discardableResult
    func insertSymptom(_ symptom: SymptomLogRow) async throws -> SymptomLogRow {
        try await insertOnce([symptom], into: "symptom_logs", retries: symptomRetries)[0]
    }

    func deleteSymptom(id: UUID) async throws {
        try await run { try await client.from("symptom_logs").delete().eq("id", value: id).execute() }
    }

    // MARK: Clinical notes (doctor only)

    func clinicalNotes(patientId: UUID) async throws -> [ClinicalNoteRow] {
        try await run {
            try await client.from("clinical_notes").select().eq("patient_id", value: patientId)
                .order("created_at", ascending: false).execute().value
        }
    }

    @discardableResult
    func insertClinicalNote(_ note: ClinicalNoteRow) async throws -> ClinicalNoteRow {
        try await insertOnce([note], into: "clinical_notes", retries: noteRetries)[0]
    }

    func deleteClinicalNote(id: UUID) async throws {
        try await run { try await client.from("clinical_notes").delete().eq("id", value: id).execute() }
    }

    // MARK: Diet plans

    func deleteDietPlan(id: UUID) async throws {
        try await run { try await client.from("diet_plans").delete().eq("id", value: id).execute() }
    }

    /// Newest first.
    func dietPlans(userId: UUID) async throws -> [DietPlanRow] {
        try await run {
            try await client.from("diet_plans").select().eq("user_id", value: userId)
                .order("created_at", ascending: false).execute().value
        }
    }

    /// Updates the plan if it exists (granted columns only), otherwise inserts it authored by the signed-in user.
    /// Making it active goes through `activate_diet_plan`, which swaps the active plan in one transaction, so a
    /// failure never leaves the user with no active plan (one active plan per user).
    func saveDietPlan(_ plan: DietPlanRow) async throws {
        try await run {
            var edit: [String: AnyJSON] = try [
                "condition_id": plan.conditionId.map(AnyJSON.string) ?? .null,
                "name": .string(plan.name),
                "notes": plan.notes.map(AnyJSON.string) ?? .null,
                "targets": AnyJSON(plan.targets),
                "meals": AnyJSON(plan.meals),
            ]
            if !plan.isActive { edit["is_active"] = .bool(false) }
            let updated: [DietPlanRow] = try await client.from("diet_plans").update(edit)
                .eq("id", value: plan.id).execute().value
            if updated.isEmpty {
                var row = plan
                row.authorId = userId ?? plan.authorId
                row.isActive = false
                try await client.from("diet_plans").insert(row).execute()
            }
            // Already active: activating again would put a doctor's old plan targets back on the profile.
            if plan.isActive && updated.first?.isActive != true { try await activateDietPlan(id: plan.id) }
        }
    }

    /// Makes this the user's only active plan; a doctor's plan also sets its targets on the profile.
    func activatePlan(id: UUID) async throws {
        try await run { try await activateDietPlan(id: id) }
    }

    private func activateDietPlan(id: UUID) async throws {
        try await client.rpc("activate_diet_plan", params: ["plan_id": id.uuidString]).execute()
    }

    // MARK: Care links (rows are created only by request_patient)

    /// Every link the signed-in doctor or patient is part of, newest first.
    func careLinks() async throws -> [CareLinkRow] {
        try await run {
            try await client.from("care_links").select().order("created_at", ascending: false).execute().value
        }
    }

    /// Doctor: ask a patient (by account email) to share their log. Fails with "No patient with that email".
    func requestPatient(email: String) async throws {
        try await run { try await client.rpc("request_patient", params: ["patient_email": email]).execute() }
    }

    /// Patient: accept or decline a pending request.
    func respondCareLink(id: UUID, accept: Bool) async throws {
        try await run {
            try await client.rpc("respond_care_link",
                                 params: ["link_id": AnyJSON.string(id.uuidString), "accept": AnyJSON.bool(accept)])
                .execute()
        }
    }

    /// Either side ends a link.
    func revokeCareLink(id: UUID) async throws {
        try await run {
            try await client.from("care_links").update(["status": CareLinkStatus.revoked]).eq("id", value: id).execute()
        }
    }

    // MARK: Recommendations

    /// Sent (doctor) or received (patient), newest first.
    func recommendations() async throws -> [RecommendationRow] {
        try await run {
            try await client.from("recommendations").select().order("created_at", ascending: false).execute().value
        }
    }

    /// Doctor only, for an accepted patient; `status` must be pending.
    func sendRecommendation(_ recommendation: RecommendationRow) async throws {
        try await insertOnce([recommendation], into: "recommendations", retries: recommendationRetries)
    }

    /// Applies targets or a plan to the patient's account in one transaction.
    func acceptRecommendation(id: UUID) async throws {
        try await run { try await client.rpc("accept_recommendation", params: ["rec_id": id.uuidString]).execute() }
    }

    func declineRecommendation(id: UUID) async throws {
        try await run {
            try await client.from("recommendations").update(["status": RecommendationStatus.declined])
                .eq("id", value: id).execute()
        }
    }

    // MARK: Saving once

    // What was last sent to each table without a success, so tapping Save again can't store it twice.
    private let customFoodRetries = RetryMemory<CustomFoodRow>()
    private let vitalRetries = RetryMemory<VitalLogRow>()
    private let symptomRetries = RetryMemory<SymptomLogRow>()
    private let noteRetries = RetryMemory<ClinicalNoteRow>()
    private let recommendationRetries = RetryMemory<RecommendationRow>()

    /// Inserts the rows (all or none). A retry of the same rows is sent with the ids of the first attempt; when
    /// the server already has those, the first attempt was saved and only its reply got lost.
    @discardableResult
    private func insertOnce<Row: RetryableEntry & Encodable & Sendable>(
        _ rows: [Row], into table: String, retries: RetryMemory<Row>
    ) async throws -> [Row] {
        guard !rows.isEmpty else { return [] }
        let (sent, isRetry) = retries.attempt(rows)
        try await run {
            do {
                try await client.from(table).insert(sent).execute()
            } catch let error as PostgrestError where isRetry && error.code == "23505" {}
        }
        retries.succeeded()
        return sent
    }

    // MARK: Errors

    /// Runs one Supabase call and rethrows server failures as `BackendError.message` with the server's text.
    @discardableResult
    func run<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            try DiarySync.checkTestConnection()
            return try await operation()
        } catch FunctionsError.httpError(_, let data) {
            let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
            throw BackendError.message(body?.error ?? "Something went wrong. Please try again.")
        } catch let error as PostgrestError {
            // A table from a migration the server doesn't have yet: PostgREST's text names its schema cache.
            if error.code == "PGRST205" || error.code == "42P01" {
                throw BackendError.notAvailable
            }
            throw BackendError.message(error.message)
        } catch let error as AuthError {
            throw BackendError.message(error.message)
        }
    }

    private struct ErrorBody: Decodable { let error: String }
}
