import Foundation

/// One local day on which food was logged. Days without food have no `LoggedDay`, so they can't pass for zero.
public struct LoggedDay: Equatable, Sendable {
    /// Start of the day.
    public let day: Date
    public let total: Nutrients
    /// How many of the day's foods don't list a mineral.
    public let unlisted: [Mineral: Int]

    public init(day: Date, foods: [Nutrients]) {
        self.day = day
        total = foods.sum()
        unlisted = Dictionary(uniqueKeysWithValues: Mineral.allCases.map { ($0, MineralIntake($0, in: foods).unlisted) })
    }

    /// Oldest first. A day with no calories at all (only water or black coffee) doesn't count as logged, as in the calendar.
    public static func group(_ foods: [(at: Date, nutrients: Nutrients)], calendar: Calendar = .current) -> [LoggedDay] {
        Dictionary(grouping: foods) { calendar.startOfDay(for: $0.at) }
            .map { LoggedDay(day: $0.key, foods: $0.value.map(\.nutrients)) }
            .filter { $0.total.kcal > 0 }
            .sorted { $0.day < $1.day }
    }
}

extension Calendar {
    /// The start of the day `days` after the one that starts at `day`. Where the clocks change at midnight a day can
    /// start at 01:00, and adding days to that alone would give 01:00 on an ordinary day too.
    func dayStart(_ days: Int, after day: Date) -> Date {
        date(byAdding: .day, value: days, to: day).map(startOfDay) ?? day
    }
}

/// Whole local days, from `start` up to but not including `end`.
public struct DayWindow: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let days: Int

    public init(start: Date, end: Date) {
        self.start = start
        self.end = max(start, end)
        // Rounded: a day on which the clocks change is an hour shorter or longer.
        days = max(Int((end.timeIntervalSince(start) / 86_400).rounded()), 0)
    }

    /// The last `count` full days. Today isn't over, so it would pull every average down.
    public static func last(_ count: Int, before now: Date, calendar: Calendar = .current) -> DayWindow {
        let today = calendar.startOfDay(for: now)
        return DayWindow(start: calendar.dayStart(-count, after: today), end: today)
    }

    /// The calendar week around `date`, starting on the calendar's first weekday.
    public static func week(of date: Date, calendar: Calendar = .current) -> DayWindow {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: date) else { return last(7, before: date, calendar: calendar) }
        return DayWindow(start: week.start, end: week.end)
    }

    /// As many days again, just before these.
    public func previous(calendar: Calendar = .current) -> DayWindow {
        DayWindow(start: calendar.dayStart(-days, after: start), end: start)
    }

    /// Only the days that are over.
    public func finished(by now: Date, calendar: Calendar = .current) -> DayWindow {
        DayWindow(start: start, end: min(end, max(start, calendar.startOfDay(for: now))))
    }

    public func contains(_ date: Date) -> Bool { date >= start && date < end }
}

/// One nutrient over a window, compared with the same number of days before it.
public struct NutrientTrend: Equatable, Sendable {
    /// Nil when nothing was logged.
    public let average: Double?
    /// Logged days the average is over.
    public let loggedDays: Int
    public let previousAverage: Double?
    /// Foods that don't list the nutrient, so the real amount is higher.
    public let unlistedFoods: Int

    public init(_ nutrient: TrendNutrient, days: [LoggedDay], window: DayWindow, calendar: Calendar = .current) {
        let before = window.previous(calendar: calendar)
        let current = days.filter { window.contains($0.day) && nutrient.value(in: $0.total) != nil }
        let earlier = days.filter { before.contains($0.day) && nutrient.value(in: $0.total) != nil }
        // A couple of days say too little about a month to call the difference a change.
        let enough = max(3, window.days / 10)
        average = nutrient.average(of: current)
        loggedDays = current.count
        previousAverage = current.count >= enough && earlier.count >= enough ? nutrient.average(of: earlier) : nil
        unlistedFoods = nutrient.mineral.map { mineral in
            days.filter { window.contains($0.day) }.reduce(0) { $0 + ($1.unlisted[mineral] ?? 0) }
        } ?? 0
    }

    /// Nil when either period has too few logged days.
    public var change: Double? { average.flatMap { now in previousAverage.map { now - $0 } } }
}

/// One bar of a trend chart: a day, or for a long window the average of a week's logged days.
public struct TrendPoint: Equatable, Sendable, Identifiable {
    public let start: Date
    /// Not included.
    public let end: Date
    public let value: Double
    public let loggedDays: Int

    public var id: Date { start }
    public var middle: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }

    /// Days without food are left out, not drawn as zero. Weeks are counted back from the end, so the newest is whole.
    public static func series(_ nutrient: TrendNutrient, days: [LoggedDay], window: DayWindow,
                              calendar: Calendar = .current) -> [TrendPoint] {
        let size = window.days > 31 ? 7 : 1
        var out: [TrendPoint] = []
        var end = window.end
        while end > window.start {
            let step = calendar.dayStart(-size, after: end)
            guard step < end else { break }
            let start = max(step, window.start)
            let inside = days.filter { $0.day >= start && $0.day < end && nutrient.value(in: $0.total) != nil }
            if let value = nutrient.average(of: inside) {
                out.append(TrendPoint(start: start, end: end, value: value, loggedDays: inside.count))
            }
            end = start
        }
        return out.reversed()
    }
}

/// How the calories split between protein, carbs and fat, as shares that add up to 1.
public struct MacroSplit: Equatable, Sendable {
    public let protein: Double
    public let carbs: Double
    public let fat: Double

    /// Nil without any of the three.
    public init?(proteinG: Double, carbsG: Double, fatG: Double) {
        let total = proteinG * 4 + carbsG * 4 + fatG * 9
        guard total > 0 else { return nil }
        protein = proteinG * 4 / total
        carbs = carbsG * 4 / total
        fat = fatG * 9 / total
    }

    public init?(days: [LoggedDay]) {
        let total = days.map(\.total).sum()
        self.init(proteinG: total.proteinG, carbsG: total.carbsG, fatG: total.fatG)
    }

    public init?(_ targets: Targets) {
        self.init(proteinG: targets.proteinG, carbsG: targets.carbsG, fatG: targets.fatG)
    }
}
