import Foundation
import NutraCore

/// A diary row that can be looked at and changed without a connection.
protocol DiaryRow: RetryableEntry, Codable, Sendable {
    static var syncTable: SyncTable { get }
    static var dateColumn: String { get }
    /// What to call it on the sync screen.
    var syncTitle: String { get }
    func forServer(minerals: Bool) -> Self
}

extension DiaryRow {
    func forServer(minerals: Bool) -> Self { self }
}

extension FoodLogRow: DiaryRow {
    static var syncTable: SyncTable { .food }
    static var dateColumn: String { "logged_at" }
    var syncTitle: String { "\(name), \(Int(total.kcal.rounded())) kcal" }
    func forServer(minerals: Bool) -> FoodLogRow {
        var row = self
        row.sendsMinerals = minerals
        return row
    }
}

extension FluidLogRow: DiaryRow {
    static var syncTable: SyncTable { .fluids }
    static var dateColumn: String { "logged_at" }
    var syncTitle: String { "Drink, \(Int(ml.rounded())) ml" }
}

extension WeightLogRow: DiaryRow {
    static var syncTable: SyncTable { .weights }
    static var dateColumn: String { "measured_at" }
    var syncTitle: String { "Weight, \(WeightUnit.current.format(kg: weightKg))" }
}

extension WorkoutRow: DiaryRow {
    static var syncTable: SyncTable { .workouts }
    static var dateColumn: String { "started_at" }
    var syncTitle: String { "\(kind.title), \(Int(durationMin.rounded())) min" }
}

extension VitalLogRow: DiaryRow {
    static var syncTable: SyncTable { .vitals }
    static var dateColumn: String { "measured_at" }
    var syncTitle: String {
        if let systolic, let diastolic { return "Blood pressure, \(systolic)/\(diastolic)" }
        return glucoseMgDl.map { "Blood sugar, \(GlucoseUnit.current.format($0))" } ?? "Blood sugar"
    }
}

extension SymptomLogRow: DiaryRow {
    static var syncTable: SyncTable { .symptoms }
    static var dateColumn: String { "logged_at" }
    var syncTitle: String { "Symptoms, \(severity) of 10" }
}

extension GlucoseUnit {
    /// The unit this person chose.
    static var current: GlucoseUnit {
        UserDefaults.standard.string(forKey: storageKey).flatMap(GlucoseUnit.init(rawValue:)) ?? .localDefault
    }
}

extension WeightUnit {
    /// The unit this person chose.
    static var current: WeightUnit {
        UserDefaults.standard.string(forKey: storageKey).flatMap(WeightUnit.init(rawValue:)) ?? .localDefault
    }
}

/// What `DiarySync` keeps to look at, one file per part.
struct SavedDiary {
    var profile: Data?
    var food = SavedRows<FoodLogRow>()
    var fluids = SavedRows<FluidLogRow>()
    var weights = SavedRows<WeightLogRow>()
    var workouts = SavedRows<WorkoutRow>()
    var vitals = SavedRows<VitalLogRow>()
    var symptoms = SavedRows<SymptomLogRow>()
    var results = FoodResults()

    func title(_ table: SyncTable, _ id: UUID) -> String {
        switch table {
        case .food: return food.rows.first { $0.id == id }?.syncTitle ?? "Food"
        case .fluids: return fluids.rows.first { $0.id == id }?.syncTitle ?? "Drink"
        case .weights: return weights.rows.first { $0.id == id }?.syncTitle ?? "Weight"
        case .workouts: return workouts.rows.first { $0.id == id }?.syncTitle ?? "Exercise"
        case .vitals: return vitals.rows.first { $0.id == id }?.syncTitle ?? "Reading"
        case .symptoms: return symptoms.rows.first { $0.id == id }?.syncTitle ?? "Symptoms"
        }
    }
}

/// Foods found lately, and the person's own.
struct FoodResults: Codable {
    var searches = RecentResults<[FoodItem]>(limit: 50)
    var barcodes = RecentResults<[FoodItem]>(limit: 200)
    var customFoods: [CustomFoodRow]?

    /// The same search again, or any food found before whose name has all the words.
    func search(_ query: String) -> [FoodItem] {
        if let found = searches[query] { return found }
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        var seen = Set<String>()
        var out: [FoodItem] = []
        for item in (searches.values + barcodes.values).joined() {
            let text = "\(item.name) \(item.brand ?? "")"
            if words.allSatisfy({ text.localizedCaseInsensitiveContains($0) }), seen.insert(item.id).inserted { out.append(item) }
        }
        return out
    }
}

/// A profile as stored on the iPhone: `ProfileRow` itself leaves out the columns that a save must not send.
struct StoredProfile: Codable {
    let profile: ProfileRow

    private enum Extra: String, CodingKey { case role, email, goalSettings = "goal_settings" }

    init(_ profile: ProfileRow) { self.profile = profile }

    init(from decoder: Decoder) throws { profile = try ProfileRow(from: decoder) }

    func encode(to encoder: Encoder) throws {
        try profile.encode(to: encoder)
        var c = encoder.container(keyedBy: Extra.self)
        try c.encode(profile.role, forKey: .role)
        try c.encode(profile.email, forKey: .email)
        if profile.backendHasGoalSettings { try c.encode(profile.goalSettings, forKey: .goalSettings) }
    }
}

extension ProfileRow {
    mutating func recomputeAutoTargets() {
        guard targetsSource == .auto else { return }
        targets = TargetCalculator.targets(stats: bodyStats, conditionIds: conditions, weeklyRateKg: weeklyRateKg)
    }

    /// Whether only the weight (and the automatic targets that follow it) was changed.
    func differsOnlyInWeight(from base: ProfileRow) -> Bool {
        var a = self, b = base
        a.weightKg = nil
        b.weightKg = nil
        a.savedCopy = nil
        b.savedCopy = nil
        a.recomputeAutoTargets()
        b.recomputeAutoTargets()
        return a == b
    }
}
