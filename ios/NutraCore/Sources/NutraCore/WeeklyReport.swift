import Foundation

/// One calendar week of food, exercise and weight against the week before.
public struct WeeklyReport: Equatable, Sendable {
    public struct Row: Equatable, Sendable, Identifiable {
        public let nutrient: TrendNutrient
        public let average: Double
        /// Nil when the week before has too few logged days.
        public let previous: Double?
        public var id: String { nutrient.id }
        public var change: Double? { previous.map { average - $0 } }
    }

    /// On how many of the logged days a target was met.
    public struct DayCount: Equatable, Sendable, Identifiable {
        public let nutrient: TrendNutrient
        public let met: Int
        public let of: Int
        public var id: String { nutrient.id }
        var share: Double { Double(met) / Double(max(of, 1)) }
    }

    public struct Exercise: Equatable, Sendable {
        public let workouts: Int
        public let minutes: Double
        public let kcal: Double
    }

    public struct Workout: Sendable {
        public let at: Date
        public let minutes: Double
        public let kcal: Double

        public init(at: Date, minutes: Double, kcal: Double) {
            self.at = at
            self.minutes = minutes
            self.kcal = kcal
        }
    }

    /// Fewer logged days than this say too little about a week.
    public static let enoughDays = 3

    public let loggedDays: Int
    /// Days of the week that are over.
    public let finishedDays: Int
    public let previousLoggedDays: Int
    /// Empty until there are enough logged days.
    public let rows: [Row]
    /// Calories first, then the limits.
    public let counts: [DayCount]
    /// Nil when nothing stands out, or when too little was eaten to call anything a success.
    public let best: DayCount?
    public let hardest: DayCount?
    public let exercise: Exercise
    public let previousExercise: Exercise
    /// The mean of the week's weigh-ins.
    public let weightKg: Double?
    public let weightChangeKg: Double?
    public let intakeIsLow: Bool

    public var hasEnoughFood: Bool { loggedDays >= Self.enoughDays }

    /// `days`, `workouts` and `weighIns` cover the week and the one before. `addsExercise`: the calorie goal grows with
    /// that day's exercise.
    public init(week: DayWindow, days: [LoggedDay], workouts: [Workout], weighIns: [WeighIn], plan: IntakePlan,
                addsExercise: Bool, now: Date, calendar: Calendar = .current) {
        let finished = week.finished(by: now, calendar: calendar)
        let before = week.previous(calendar: calendar)
        let current = days.filter { finished.contains($0.day) }
        let earlier = days.filter { before.contains($0.day) }
        let enough = current.count >= Self.enoughDays
        loggedDays = current.count
        finishedDays = finished.days
        previousLoggedDays = earlier.count
        intakeIsLow = plan.isLow(current)

        rows = !enough ? [] : plan.nutrients.compactMap { nutrient in
            guard let average = nutrient.average(of: current) else { return nil }
            return Row(nutrient: nutrient, average: average,
                       previous: earlier.count >= Self.enoughDays ? nutrient.average(of: earlier) : nil)
        }

        var burned: [Date: Double] = [:]
        if addsExercise { for w in workouts { burned[calendar.startOfDay(for: w.at), default: 0] += w.kcal } }
        func count(_ nutrient: TrendNutrient, in days: [LoggedDay]) -> DayCount? {
            let met = days.compactMap { plan.isMet(nutrient, by: $0.total, exerciseKcal: burned[$0.day] ?? 0, on: $0.day, calendar: calendar) }
            return met.isEmpty ? nil : DayCount(nutrient: nutrient, met: met.filter { $0 }.count, of: met.count)
        }
        counts = !enough ? [] : plan.nutrients
            .filter { $0 == .calories || plan.aim($0) == .limit }
            .compactMap { count($0, in: current) }

        // Limits are easy to keep on a day with hardly any food, and that is nothing to praise.
        let fed = current.filter { $0.total.kcal >= plan.minimumKcal }
        let ranked = intakeIsLow || fed.count < Self.enoughDays ? [] : plan.nutrients.compactMap { count($0, in: fed) }
            .filter { $0.of >= Self.enoughDays }
        let top = ranked.reduce(nil as DayCount?) { $0.map { $0.share } ?? -1 >= $1.share ? $0 : $1 }
        let bottom = ranked.reduce(nil as DayCount?) { $0.map { $0.share } ?? 2 <= $1.share ? $0 : $1 }
        best = top.flatMap { $0.share >= 0.5 ? $0 : nil }
        hardest = bottom.flatMap { $0.share < 1 && $0.nutrient != top?.nutrient ? $0 : nil }

        func total(_ window: DayWindow) -> Exercise {
            let inside = workouts.filter { window.contains($0.at) }
            return Exercise(workouts: inside.count, minutes: inside.reduce(0) { $0 + $1.minutes },
                            kcal: inside.reduce(0) { $0 + $1.kcal })
        }
        exercise = total(week)
        previousExercise = total(before)

        func weight(_ window: DayWindow) -> Double? {
            let kgs = weighIns.filter { window.contains($0.at) }.map(\.kg)
            return kgs.isEmpty ? nil : kgs.reduce(0, +) / Double(kgs.count)
        }
        let now = weight(week)
        weightKg = now
        weightChangeKg = now.flatMap { now in weight(before).map { now - $0 } }
    }
}
