import Foundation
import NutraCore
import Observation

/// One week of someone's plan.
@Observable
@MainActor
final class MealPlanModel {
    private(set) var week = PlanWeek(containing: Date())
    private(set) var entries: [MealPlanEntry] = []
    /// False until this week's entries arrive: an empty week must not show before that.
    private(set) var loaded = false
    var error: String?
    /// The entry being saved, moved or removed.
    private(set) var busy: UUID?

    func show(_ week: PlanWeek) {
        self.week = week
        entries = []
        loaded = false
        error = nil
    }

    func load() async {
        guard let userId = Backend.shared.userId else { return }
        let week = self.week
        do {
            let found = try await Backend.shared.mealPlan(userId: userId, from: week.keys[0], to: week.keys[PlanWeek.length - 1])
            guard week == self.week else { return }  // another week was opened meanwhile
            entries = found
            loaded = true
            error = nil
        } catch {
            if Task.isCancelled || week != self.week { return }
            self.error = Self.text(error)
        }
    }

    private static func text(_ error: Error) -> String {
        error.isNoConnection ? "The meal planner needs an internet connection. Your diary works without one." : error.localizedDescription
    }

    /// Runs one change, then reloads the week.
    func change(_ entry: MealPlanEntry, _ work: () async throws -> Void) async {
        guard busy == nil else { return }
        busy = entry.id
        defer { busy = nil }
        do {
            try await work()
            await load()
        } catch {
            self.error = Self.text(error)
        }
    }

    // MARK: Days

    /// Nil when today isn't in this week.
    var todayIndex: Int? { week.keys.firstIndex(of: DayKey.key(for: Date())) }

    /// The first day that isn't over; 7 for a past week.
    var firstOpenDay: Int {
        let today = DayKey.key(for: Date())
        return week.keys.firstIndex { $0 >= today } ?? PlanWeek.length
    }

    func entries(on day: Int) -> [MealPlanEntry] { entries.filter { $0.day == week.keys[day] } }

    var foods: [PlannedFood] {
        entries.compactMap { entry in
            guard let day = week.keys.firstIndex(of: entry.day) else { return nil }
            return PlannedFood(id: entry.id, day: day, meal: entry.meal, recipeId: entry.recipe?.id,
                               servings: entry.servings, nutrition: entry.nutrition, eaten: entry.eaten)
        }
    }

    /// For the grocery list, where the person's own dishes have ingredients too.
    func groceryFoods(own meals: [SavedMealRow]) -> [PlannedFood] {
        let own = Dictionary(entries.compactMap { entry in entry.ownDish(in: meals).map { (entry.id, $0.ref) } }, uniquingKeysWith: { a, _ in a })
        return foods.map { food in
            var food = food
            food.recipeId = food.recipeId ?? own[food.id]
            return food
        }
    }

    /// The days "Plan my week" may fill: from today on, and of today only the meals still to come.
    func daysToFill(_ meals: Set<Meal>, today: DayModel?) -> [WeekPlanner.Day] {
        let foods = self.foods
        return (firstOpenDay..<PlanWeek.length).map { index in
            guard index == todayIndex else { return WeekPlanner.Day(index: index, foods: foods, wanted: meals) }
            let ahead = MealSlot.ahead(at: Date())
            guard let today, today.loaded, Calendar.current.isDateInToday(today.date) else {
                return WeekPlanner.Day(index: index, foods: foods, wanted: meals, ahead: ahead)
            }
            return WeekPlanner.Day(index: index, foods: foods, wanted: meals,
                                   diary: (today.consumed, Set(today.logs.map(\.meal))), ahead: ahead)
        }
    }
}
