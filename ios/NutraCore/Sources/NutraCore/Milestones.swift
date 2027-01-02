import Foundation

/// Something a person has done, worked out from what they logged. About habits only, never about weight or eating less.
/// Nothing is ever taken back: a day without logging changes no number here.
public struct Milestone: Equatable, Sendable, Identifiable {
    public enum Kind: String, CaseIterable, Sendable { case foodDays, recipes, readingsInARow, readingDays }

    public let kind: Kind
    public let goal: Int
    /// How far it got, at most `goal`. For days in a row this is the best run so far, not the current one.
    public let count: Int
    public let reachedOn: Date?

    public var id: String { "\(kind.rawValue)-\(goal)" }

    public var title: String {
        switch kind {
        case .foodDays: return goal == 1 ? "First day logged" : goal == 7 ? "First week logged" : "\(goal) days logged"
        case .recipes: return goal == 1 ? "First recipe tried" : "\(goal) recipes tried"
        case .readingsInARow: return "Readings \(goal) days in a row"
        case .readingDays: return goal == 1 ? "First reading logged" : "Readings on \(goal) days"
        }
    }

    public var detail: String {
        switch kind {
        case .foodDays: return "Days with any food in the diary. They don't have to be in a row."
        case .recipes: return "Different recipes added to the diary, yours or NutraVision's."
        case .readingsInARow: return "Blood pressure or blood sugar. Your best run counts, whenever it was."
        case .readingDays: return "Days with a blood pressure or blood sugar reading."
        }
    }

    public static let goals: [Kind: [Int]] = [.foodDays: [1, 7, 30, 100], .recipes: [1, 10, 25], .readingsInARow: [7],
                                             .readingDays: [1, 30]]

    /// The most days worth loading: later ones change nothing.
    public static func mostDays(_ kind: Kind) -> Int { goals[kind]?.max() ?? 0 }

    /// `recipes` are the diary entries that come from a recipe. Food milestones are left out when `intakeIsLow`: nothing
    /// about a diary of very small days is to be cheered on.
    public static func all(food: [Date], recipes: [(at: Date, id: String)], readings: [Date], intakeIsLow: Bool, now: Date,
                           calendar: Calendar = .current) -> [Milestone] {
        func days(_ dates: [Date]) -> [Date] { Set(dates.filter { $0 <= now }.map(calendar.startOfDay)).sorted() }
        var firsts: [String: Date] = [:]
        for recipe in recipes where recipe.at <= now { firsts[recipe.id] = min(firsts[recipe.id] ?? recipe.at, recipe.at) }
        let readingDays = days(readings)

        return Kind.allCases.flatMap { kind -> [Milestone] in
            let reached: [Date]
            switch kind {
            case .foodDays: reached = intakeIsLow ? [] : days(food)
            case .recipes: reached = firsts.values.sorted()
            case .readingsInARow: reached = bestRun(readingDays, atMost: mostDays(kind), calendar: calendar)
            case .readingDays: reached = readingDays
            }
            if kind == .foodDays, intakeIsLow { return [] }
            return (goals[kind] ?? []).map { goal in
                Milestone(kind: kind, goal: goal, count: min(reached.count, goal), reachedOn: reached.count >= goal ? reached[goal - 1] : nil)
            }
        }
    }

    /// The first run of `atMost` days in a row, or else the longest one.
    private static func bestRun(_ days: [Date], atMost: Int, calendar: Calendar) -> [Date] {
        var best: [Date] = [], run: [Date] = []
        for day in days {
            run = run.last.map { calendar.dayStart(1, after: $0) == day } == true ? run + [day] : [day]
            if run.count > best.count { best = run }
            if best.count == atMost { break }
        }
        return best
    }
}
