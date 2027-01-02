import Foundation
import NutraCore
import Observation

/// What the planner and the grocery list remember on this phone only: foods to avoid, staples, own items and ticks.
/// They belong to one account. `forget()` runs when that account signs out, and another one signing in finds none.
@Observable
@MainActor
final class PlannerChoices {
    struct OwnItem: Codable, Identifiable, Equatable {
        var id = UUID()
        var name: String
        var bought = false
    }

    private struct Saved: Codable {
        var userId: UUID
        /// Nil until the person has answered: an empty list after a new sign-in must not pass for "nothing to avoid".
        var avoid: FoodsToAvoid?
        var styles: Set<String> = []
        /// `RecipeFood.fdcId` of what is always at home.
        var staples: Set<Int> = []
        var ownItems: [OwnItem] = []
        /// By week, then by food: the grams needed when it was ticked. When more is needed later, the tick goes.
        var ticked: [String: [Int: Double]] = [:]
    }

    static let shared = PlannerChoices()
    private static let key = "planner.choices"

    private var saved: Saved? {
        didSet {
            guard let saved, let data = try? JSONEncoder().encode(saved) else { return }
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }

    private init() {}

    /// Call when a screen that uses this appears.
    func open() {
        guard let userId = Backend.shared.userId, saved?.userId != userId else { return }
        let stored = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        saved = stored?.userId == userId ? stored : Saved(userId: userId)
    }

    static func forget() {
        shared.saved = nil
        UserDefaults.standard.removeObject(forKey: key)
    }

    var avoid: FoodsToAvoid? {
        get { saved?.avoid }
        set { saved?.avoid = newValue }
    }

    var styles: Set<RecipeStyle> {
        get { Set((saved?.styles ?? []).compactMap(RecipeStyle.init(rawValue:))) }
        set { saved?.styles = Set(newValue.map(\.rawValue)) }
    }

    // MARK: Grocery list

    var ownItems: [OwnItem] {
        get { saved?.ownItems ?? [] }
        set { saved?.ownItems = newValue }
    }

    func isStaple(_ item: GroceryItem) -> Bool { saved?.staples.contains(item.id) == true }

    func setStaple(_ item: GroceryItem, _ atHome: Bool) {
        saved?.staples.set(item.id, atHome)
    }

    func isTicked(_ item: GroceryItem, week: String) -> Bool {
        guard let grams = saved?.ticked[week]?[item.id] else { return false }
        return item.grams <= grams + 1
    }

    func setTicked(_ item: GroceryItem, _ ticked: Bool, week: String) {
        guard var all = saved?.ticked else { return }
        all[week, default: [:]][item.id] = ticked ? item.grams : nil
        // Ticks of weeks long gone are of no use.
        for old in all.keys.sorted().dropLast(4) where old != week { all[old] = nil }
        saved?.ticked = all
    }
}

extension Set {
    /// Puts `member` in or takes it out.
    mutating func set(_ member: Element, _ isIn: Bool) {
        if isIn { insert(member) } else { remove(member) }
    }
}
