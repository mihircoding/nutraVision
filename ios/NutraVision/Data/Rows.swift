import Foundation
import NutraCore

// Swift mirrors of the tables in supabase/migrations/0001_init.sql. Keys are spelled out (no global key
// strategy); nutrient and target columns are flattened into the row the way `PlanItem` does it.
// `created_at` is never read. Custom Codable lives in extensions so each row keeps its memberwise init.

enum Role: String, Codable { case patient, doctor }

enum TargetsSource: String, Codable { case auto, custom, doctor }

enum FoodSource: String, Codable { case manual, search, barcode, glassesAI = "glasses_ai", photoAI = "photo_ai", plan }

/// Where a workout or weight entry came from.
enum EntrySource: String, Codable { case manual, healthkit }

// MARK: - profiles

struct ProfileRow: Codable, Identifiable, Equatable {
    var id: UUID
    var role: Role
    var fullName: String
    var email: String
    var birthDate: String?  // Postgres date, "yyyy-MM-dd"
    var sex: Sex
    var heightCm: Double?
    var weightKg: Double?
    var activity: Activity
    var conditions: [String]  // ConditionCatalog ids, first = primary
    var goalWeightKg: Double?
    var weeklyRateKg: Double
    var targets: Targets
    var targetsSource: TargetsSource
    var addExerciseKcal: Bool
    var specialty: String?
    var licenseNumber: String?
    /// Doctors only: an administrator has checked the license (`verified_at` is set). Read-only here.
    var isVerified: Bool
    /// Patients only: a daily fluid limit from their doctor, in ml; nil = none.
    var fluidLimitMl: Double?
    /// False on a backend without migration 0006: then `fluid_limit_ml` is neither shown nor sent.
    var backendHasFluidLimit = true
    /// Patients only: daily limits from their care team, in mg; nil = none.
    var potassiumLimitMg: Double?
    var phosphorusLimitMg: Double?
    /// False on a backend without migration 0010: then the limits, and foods' potassium and phosphorus, are never sent.
    var backendHasMinerals = true
    /// Set when this comes from the copy on this iPhone: the server's profile as it was then. `AppModel.saveProfile` works
    /// out from it what was changed, so an old copy never overwrites a doctor's newer targets.
    var savedCopy: Data?
    /// Goals by weekday and per meal. Saved on their own (`changeGoalSettings`), never with the profile.
    var goalSettings = GoalSettings()
    /// False on a backend without migration 0016.
    var backendHasGoalSettings = false

    var mineralLimits: MineralLimits { MineralLimits(potassiumMg: potassiumLimitMg, phosphorusMg: phosphorusLimitMg) }

    var bodyStats: BodyStats {
        BodyStats(sex: sex, birthDate: birthDate.flatMap(Self.date(fromDay:)), heightCm: heightCm,
                  weightKg: weightKg, activity: activity)
    }

    var isPregnant: Bool { conditions.contains("pregnancy") }
    var displayName: String { fullName.isEmpty ? email : fullName }

    /// The birth date as written in the profile, whatever this device's time zone.
    var birthDateText: String? {
        birthDate.flatMap(Self.date(fromDay:))?
            .formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: .gmt))
    }

    /// "yyyy-MM-dd" to midnight UTC, the calendar `TargetCalculator` counts age in.
    static func date(fromDay day: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = .withFullDate
        return formatter.date(from: day)
    }

    enum CodingKeys: String, CodingKey {
        case id, role, email, sex, activity, conditions, specialty
        case fullName = "full_name"
        case birthDate = "birth_date"
        case heightCm = "height_cm"
        case weightKg = "weight_kg"
        case goalWeightKg = "goal_weight_kg"
        case weeklyRateKg = "weekly_rate_kg"
        case targetsSource = "targets_source"
        case addExerciseKcal = "add_exercise_kcal"
        case licenseNumber = "license_number"
        case verifiedAt = "verified_at"
        case fluidLimitMl = "fluid_limit_ml"
        case potassiumLimitMg = "potassium_limit_mg"
        case phosphorusLimitMg = "phosphorus_limit_mg"
        case goalSettings = "goal_settings"
    }
}

extension ProfileRow {
    /// New sign-ups and doctors have null body columns; those decode to neutral defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        role = try c.decode(Role.self, forKey: .role)
        fullName = try c.decodeIfPresent(String.self, forKey: .fullName) ?? ""
        email = try c.decodeIfPresent(String.self, forKey: .email) ?? ""
        birthDate = try c.decodeIfPresent(String.self, forKey: .birthDate)
        sex = try c.decodeIfPresent(Sex.self, forKey: .sex) ?? .unspecified
        heightCm = try c.decodeIfPresent(Double.self, forKey: .heightCm)
        weightKg = try c.decodeIfPresent(Double.self, forKey: .weightKg)
        activity = try c.decodeIfPresent(Activity.self, forKey: .activity) ?? .sedentary
        conditions = try c.decode([String].self, forKey: .conditions)
        goalWeightKg = try c.decodeIfPresent(Double.self, forKey: .goalWeightKg)
        weeklyRateKg = try c.decodeIfPresent(Double.self, forKey: .weeklyRateKg) ?? 0
        targets = try Targets(from: decoder)
        targetsSource = try c.decode(TargetsSource.self, forKey: .targetsSource)
        addExerciseKcal = try c.decode(Bool.self, forKey: .addExerciseKcal)
        specialty = try c.decodeIfPresent(String.self, forKey: .specialty)
        licenseNumber = try c.decodeIfPresent(String.self, forKey: .licenseNumber)
        // No `verified_at` key at all means the backend predates doctor verification (migration 0004).
        isVerified = try !c.contains(.verifiedAt) || !c.decodeNil(forKey: .verifiedAt)
        fluidLimitMl = try c.decodeIfPresent(Double.self, forKey: .fluidLimitMl)
        backendHasFluidLimit = c.contains(.fluidLimitMl)
        potassiumLimitMg = try c.decodeIfPresent(Double.self, forKey: .potassiumLimitMg)
        phosphorusLimitMg = try c.decodeIfPresent(Double.self, forKey: .phosphorusLimitMg)
        backendHasMinerals = c.contains(.potassiumLimitMg)
        // Lenient: settings this version can't read must not keep the profile from loading.
        goalSettings = ((try? c.decodeIfPresent(GoalSettings.self, forKey: .goalSettings)) ?? nil) ?? GoalSettings()
        backendHasGoalSettings = c.contains(.goalSettings)
    }

    /// Every editable column, nil as null. `role`, `email` and `verified_at` are never sent: a trigger rejects changing them.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(fullName, forKey: .fullName)
        try c.encode(birthDate, forKey: .birthDate)
        try c.encode(sex, forKey: .sex)
        try c.encode(heightCm, forKey: .heightCm)
        try c.encode(weightKg, forKey: .weightKg)
        try c.encode(activity, forKey: .activity)
        try c.encode(conditions, forKey: .conditions)
        try c.encode(goalWeightKg, forKey: .goalWeightKg)
        try c.encode(weeklyRateKg, forKey: .weeklyRateKg)
        try targets.encode(to: encoder)
        try c.encode(targetsSource, forKey: .targetsSource)
        try c.encode(addExerciseKcal, forKey: .addExerciseKcal)
        try c.encode(specialty, forKey: .specialty)
        try c.encode(licenseNumber, forKey: .licenseNumber)
        if backendHasFluidLimit { try c.encode(fluidLimitMl, forKey: .fluidLimitMl) }
        if backendHasMinerals {
            try c.encode(potassiumLimitMg, forKey: .potassiumLimitMg)
            try c.encode(phosphorusLimitMg, forKey: .phosphorusLimitMg)
        }
    }
}

extension ProfileRow {
    /// This profile with only what was changed between `base` and `edited`. A form left open must not undo a weigh-in
    /// or a doctor's targets that arrived meanwhile: a save sends every column.
    func applyingChanges(from base: ProfileRow, to edited: ProfileRow) -> ProfileRow {
        var out = self
        func take<T: Equatable>(_ path: WritableKeyPath<ProfileRow, T>) {
            if edited[keyPath: path] != base[keyPath: path] { out[keyPath: path] = edited[keyPath: path] }
        }
        take(\.birthDate)
        take(\.sex)
        take(\.heightCm)
        take(\.weightKg)
        take(\.activity)
        take(\.conditions)
        take(\.goalWeightKg)
        take(\.weeklyRateKg)
        take(\.addExerciseKcal)
        take(\.fluidLimitMl)
        take(\.potassiumLimitMg)
        take(\.phosphorusLimitMg)
        // Automatic targets follow the body and are worked out again; typed ones, or a reset to automatic, are a choice.
        if edited.targetsSource == .auto {
            if base.targetsSource != .auto {
                out.targets = edited.targets
                out.targetsSource = .auto
            }
        } else if edited.targetsSource != base.targetsSource || edited.targets != base.targets {
            out.targets = targets.applyingChanges(from: base.targets, to: edited.targets)
            out.targetsSource = edited.targetsSource
        }
        return out
    }
}

// MARK: - food_logs, custom_foods

struct FoodLogRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var loggedAt: Date
    var meal: Meal
    var name: String
    var brand: String?
    var servingDesc: String
    var servingGrams: Double?
    var servings: Double
    var perServing: Nutrients
    var source: FoodSource
    var sourceRef: String?
    var aiConfidence: String?
    var scanId: UUID?
    /// See `ProfileRow.backendHasMinerals`; `Backend` sets it before a save.
    var sendsMinerals = true

    var total: Nutrients { perServing.scaled(by: servings) }

    enum CodingKeys: String, CodingKey {
        case id, meal, name, brand, servings, source
        case userId = "user_id"
        case loggedAt = "logged_at"
        case servingDesc = "serving_desc"
        case servingGrams = "serving_grams"
        case sourceRef = "source_ref"
        case aiConfidence = "ai_confidence"
        case scanId = "scan_id"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
    }
}

extension FoodLogRow {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        userId = try c.decode(UUID.self, forKey: .userId)
        loggedAt = try c.decode(Date.self, forKey: .loggedAt)
        meal = try c.decode(Meal.self, forKey: .meal)
        name = try c.decode(String.self, forKey: .name)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        servingDesc = try c.decodeIfPresent(String.self, forKey: .servingDesc) ?? ""
        servingGrams = try c.decodeIfPresent(Double.self, forKey: .servingGrams)
        servings = try c.decode(Double.self, forKey: .servings)
        perServing = try Nutrients(from: decoder)
        source = try c.decode(FoodSource.self, forKey: .source)
        sourceRef = try c.decodeIfPresent(String.self, forKey: .sourceRef)
        aiConfidence = try c.decodeIfPresent(String.self, forKey: .aiConfidence)
        scanId = try c.decodeIfPresent(UUID.self, forKey: .scanId)
    }

    /// Every column, nil as null, so a bulk insert sends the same keys for each row and an update can clear a field.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(userId, forKey: .userId)
        try c.encode(loggedAt, forKey: .loggedAt)
        try c.encode(meal, forKey: .meal)
        try c.encode(name, forKey: .name)
        try c.encode(brand, forKey: .brand)
        try c.encode(servingDesc, forKey: .servingDesc)
        try c.encode(servingGrams, forKey: .servingGrams)
        try c.encode(servings, forKey: .servings)
        try perServing.withoutMinerals.encode(to: encoder)
        if sendsMinerals {
            try c.encode(perServing.potassiumMg, forKey: .potassiumMg)
            try c.encode(perServing.phosphorusMg, forKey: .phosphorusMg)
        }
        try c.encode(source, forKey: .source)
        try c.encode(sourceRef, forKey: .sourceRef)
        try c.encode(aiConfidence, forKey: .aiConfidence)
        try c.encode(scanId, forKey: .scanId)
    }
}

struct CustomFoodRow: Codable, Identifiable, Equatable {
    var id = UUID()
    var userId: UUID
    var name: String
    var brand: String?
    var servingDesc: String
    var servingGrams: Double?
    var perServing: Nutrients
    /// See `ProfileRow.backendHasMinerals`; `Backend` sets it before a save.
    var sendsMinerals = true

    enum CodingKeys: String, CodingKey {
        case id, name, brand
        case userId = "user_id"
        case servingDesc = "serving_desc"
        case servingGrams = "serving_grams"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
    }
}

extension CustomFoodRow {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        userId = try c.decode(UUID.self, forKey: .userId)
        name = try c.decode(String.self, forKey: .name)
        brand = try c.decodeIfPresent(String.self, forKey: .brand)
        servingDesc = try c.decodeIfPresent(String.self, forKey: .servingDesc) ?? ""
        servingGrams = try c.decodeIfPresent(Double.self, forKey: .servingGrams)
        perServing = try Nutrients(from: decoder)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(userId, forKey: .userId)
        try c.encode(name, forKey: .name)
        try c.encode(brand, forKey: .brand)
        try c.encode(servingDesc, forKey: .servingDesc)
        try c.encode(servingGrams, forKey: .servingGrams)
        try perServing.withoutMinerals.encode(to: encoder)
        if sendsMinerals {
            try c.encode(perServing.potassiumMg, forKey: .potassiumMg)
            try c.encode(perServing.phosphorusMg, forKey: .phosphorusMg)
        }
    }
}

// MARK: - workouts, weight_logs

struct WorkoutRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var startedAt: Date
    var kind: ExerciseKind
    var durationMin: Double
    var kcal: Double
    var distanceKm: Double?
    var notes: String?
    var source: EntrySource
    var healthkitUuid: String?

    enum CodingKeys: String, CodingKey {
        case id, kind, kcal, notes, source
        case userId = "user_id"
        case startedAt = "started_at"
        case durationMin = "duration_min"
        case distanceKm = "distance_km"
        case healthkitUuid = "healthkit_uuid"
    }
}

struct WeightLogRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var measuredAt: Date
    var weightKg: Double
    var source: EntrySource
    var healthkitUuid: String?

    enum CodingKeys: String, CodingKey {
        case id, source
        case userId = "user_id"
        case measuredAt = "measured_at"
        case weightKg = "weight_kg"
        case healthkitUuid = "healthkit_uuid"
    }

    var weighIn: WeighIn { WeighIn(at: measuredAt, kg: weightKg) }
}

// MARK: - diet_plans

struct DietPlanRow: Codable, Identifiable, Equatable {
    var id = UUID()
    var userId: UUID
    /// Nil once the author (a doctor) has deleted their account; the plan stays with the patient.
    var authorId: UUID?
    var conditionId: String?
    var name: String
    var notes: String?
    var targets: Targets  // jsonb, same keys as the profile targets
    var meals: [PlanMeal]  // jsonb
    var isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, notes, targets, meals
        case userId = "user_id"
        case authorId = "author_id"
        case conditionId = "condition_id"
        case isActive = "is_active"
    }
}

// MARK: - care_links, recommendations

// MARK: - vital_logs, fluid_logs, clinical_notes

enum VitalKind: String, Codable { case glucose, bloodPressure = "blood_pressure" }

/// One blood pressure or glucose reading; the other kind's columns are nil.
struct VitalLogRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var measuredAt: Date
    var kind: VitalKind
    var glucoseMgDl: Double?
    var glucoseContext: GlucoseContext?
    var systolic: Int?
    var diastolic: Int?
    var pulse: Int?
    var note: String?
    /// These three are nil for a typed reading, so they are never sent to a server without migration 0017.
    var source: EntrySource?
    /// The app or device that wrote it to Apple Health.
    var sourceName: String?
    var healthkitUuid: String?

    func bloodPressureCategory(pregnant: Bool) -> BloodPressureCategory? {
        guard let systolic, let diastolic else { return nil }
        return BloodPressureCategory.classify(systolic: systolic, diastolic: diastolic, pregnant: pregnant)
    }

    func glucoseCategory(pregnant: Bool) -> GlucoseCategory? {
        glucoseMgDl.map { GlucoseCategory.classify(mgDl: $0, context: glucoseContext ?? .other, pregnant: pregnant) }
    }

    enum CodingKeys: String, CodingKey {
        case id, kind, systolic, diastolic, pulse, note, source
        case sourceName = "source_name"
        case healthkitUuid = "healthkit_uuid"
        case userId = "user_id"
        case measuredAt = "measured_at"
        case glucoseMgDl = "glucose_mg_dl"
        case glucoseContext = "glucose_context"
    }
}

struct FluidLogRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var loggedAt: Date
    var ml: Double

    enum CodingKeys: String, CodingKey {
        case id, ml
        case userId = "user_id"
        case loggedAt = "logged_at"
    }
}

/// A doctor's private note about a patient. Only its author can read it.
struct ClinicalNoteRow: Codable, Identifiable, Equatable {
    var id = UUID()
    var createdAt = Date()
    var doctorId: UUID
    var patientId: UUID
    var body: String

    enum CodingKeys: String, CodingKey {
        case id, body
        case createdAt = "created_at"
        case doctorId = "doctor_id"
        case patientId = "patient_id"
    }
}

/// One symptom diary entry. Unknown symptom names (from a newer app version) are skipped when decoding.
struct SymptomLogRow: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var userId: UUID
    var loggedAt: Date
    var symptoms: [Symptom]
    var severity: Int
    var bristol: Int?
    var note: String?

    var entry: SymptomEntry { SymptomEntry(time: loggedAt, symptoms: symptoms, severity: severity) }

    enum CodingKeys: String, CodingKey {
        case id, symptoms, severity, bristol, note
        case userId = "user_id"
        case loggedAt = "logged_at"
    }
}

extension SymptomLogRow {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        userId = try c.decode(UUID.self, forKey: .userId)
        loggedAt = try c.decode(Date.self, forKey: .loggedAt)
        symptoms = try c.decode([String].self, forKey: .symptoms).compactMap(Symptom.init(rawValue:))
        severity = try c.decode(Int.self, forKey: .severity)
        bristol = try c.decodeIfPresent(Int.self, forKey: .bristol)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }
}

enum CareLinkStatus: String, Codable { case pending, accepted, declined, revoked }

struct CareLinkRow: Codable, Identifiable, Equatable {
    var id: UUID
    var doctorId: UUID
    var patientId: UUID
    var patientEmail: String?  // as the doctor typed it
    var status: CareLinkStatus
    var respondedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, status
        case doctorId = "doctor_id"
        case patientId = "patient_id"
        case patientEmail = "patient_email"
        case respondedAt = "responded_at"
    }
}

enum RecommendationKind: String, Codable { case targets, dietPlan = "diet_plan", note }

enum RecommendationStatus: String, Codable { case pending, accepted, declined }

/// `{targets}` | `{diet_plan}` | `{}` (a note).
struct RecommendationPayload: Codable, Equatable {
    var targets: Targets?
    var dietPlan: DietPlanDraft?

    enum CodingKeys: String, CodingKey {
        case targets
        case dietPlan = "diet_plan"
    }
}

/// The plan `accept_recommendation` copies into the patient's diet_plans.
struct DietPlanDraft: Codable, Equatable {
    var name: String
    var conditionId: String
    var notes: String
    var targets: Targets
    var meals: [PlanMeal]

    enum CodingKeys: String, CodingKey {
        case name, notes, targets, meals
        case conditionId = "condition_id"
    }
}

struct RecommendationRow: Codable, Identifiable, Equatable {
    var id = UUID()
    var doctorId: UUID
    var patientId: UUID
    var kind: RecommendationKind
    var payload: RecommendationPayload
    var message: String?
    var status: RecommendationStatus = .pending
    var respondedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id, kind, payload, message, status
        case doctorId = "doctor_id"
        case patientId = "patient_id"
        case respondedAt = "responded_at"
    }
}

// MARK: - Retrying a save

extension FoodLogRow: RetryableEntry {
    var entryDate: Date? { get { loggedAt } set { if let newValue { loggedAt = newValue } } }
}
extension WorkoutRow: RetryableEntry {
    var entryDate: Date? { get { startedAt } set { if let newValue { startedAt = newValue } } }
}
extension WeightLogRow: RetryableEntry {
    var entryDate: Date? { get { measuredAt } set { if let newValue { measuredAt = newValue } } }
}
extension VitalLogRow: RetryableEntry {
    var entryDate: Date? { get { measuredAt } set { if let newValue { measuredAt = newValue } } }
}
extension FluidLogRow: RetryableEntry {
    var entryDate: Date? { get { loggedAt } set { if let newValue { loggedAt = newValue } } }
}
extension SymptomLogRow: RetryableEntry {
    var entryDate: Date? { get { loggedAt } set { if let newValue { loggedAt = newValue } } }
}
extension ClinicalNoteRow: RetryableEntry {
    var entryDate: Date? { get { createdAt } set { if let newValue { createdAt = newValue } } }
}
extension CustomFoodRow: RetryableEntry {
    var entryDate: Date? { get { nil } set {} }
}
extension RecommendationRow: RetryableEntry {
    var entryDate: Date? { get { nil } set {} }
}
