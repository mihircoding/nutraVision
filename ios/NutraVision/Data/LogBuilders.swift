import Foundation
import NutraCore

extension FoodLogRow {
    /// Today logs at the current time; another day logs at noon of that day.
    static func loggedAt(for date: Date) -> Date {
        if Calendar.current.isDateInToday(date) { return Date() }
        return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
    }

    init(item: FoodItem, userId: UUID, date: Date, meal: Meal, servings: Double, source: FoodSource) {
        self.init(userId: userId, loggedAt: Self.loggedAt(for: date), meal: meal, name: item.name, brand: item.brand,
                  servingDesc: item.servingDesc, servingGrams: item.servingGrams, servings: servings,
                  perServing: item.perServing, source: source, sourceRef: item.sourceRef)
    }

    /// One row per analyzed item: servings 1, the serving is the item's grams, nutrients as given.
    init(analyzed: AnalyzedItem, userId: UUID, date: Date, meal: Meal, source: FoodSource, scanId: UUID) {
        self.init(userId: userId, loggedAt: Self.loggedAt(for: date), meal: meal, name: analyzed.name, brand: nil,
                  servingDesc: "\(Int(analyzed.grams.rounded())) \(analyzed.unit)", servingGrams: analyzed.grams, servings: 1,
                  perServing: analyzed.nutrients, source: source, sourceRef: analyzed.sourceRef,
                  aiConfidence: analyzed.confidence.rawValue, scanId: scanId)
    }
}

extension AppModel {
    /// Inserts the rows, then refreshes today so Dashboard and Diary show them. A failed refresh is not an
    /// error: the rows are saved, and a retry would duplicate them.
    func addLogs(_ rows: [FoodLogRow]) async throws {
        let saved = try await Backend.shared.insertFoodLogs(rows)
        // Shown even if the reload below fails, or the food would look unsaved and be added again.
        rollOverIfNeeded()
        if let today {
            let known = Set(today.logs.map(\.id))
            today.logs += saved.filter { Calendar.current.isDate($0.loggedAt, inSameDayAs: today.date) && !known.contains($0.id) }
        }
        for row in saved { await HealthSync.shared.save(row) }  // best-effort, never throws
        try? await reloadToday()
    }

    /// Judges a food against the day it is being added to: `day` when logging into a past or future diary
    /// day, otherwise today.
    func verdict(name: String, item: Nutrients, day: DayModel? = nil) -> Verdict {
        let target = day ?? today
        return HealthVerdict.evaluate(name: name, item: item, targets: targets, dailyGoalKcal: goalKcal(for: target),
                                      consumed: target?.consumed ?? .zero, conditionIds: profile?.conditions ?? [],
                                      mineralLimits: profile?.mineralLimits ?? .none)
    }

    /// What `foods` leave out that this person needs to know, for `VerdictBadge`: potassium only for those who count it.
    func missing(_ listed: [String], in foods: [Nutrients]) -> [String] {
        let counted = (profile?.mineralLimits ?? .none).counted(conditionIds: profile?.conditions ?? [])
        return listed + counted.filter { mineral in foods.contains { $0[keyPath: mineral.path] == nil } }.map(\.rawValue)
    }
}
