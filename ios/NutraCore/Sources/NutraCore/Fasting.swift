import Foundation

/// Hours without food, then hours for eating. Nothing longer than 16 hours on purpose.
public enum FastingPlan: Int, Codable, CaseIterable, Identifiable, Sendable {
    case twelve = 12, fourteen = 14, sixteen = 16

    public var id: Int { rawValue }
    public var hours: Int { rawValue }
    public var eatingHours: Int { 24 - rawValue }
    public var title: String { "\(hours):\(eatingHours)" }
    public var seconds: TimeInterval { Double(hours) * 3600 }
}

/// One fast. It ends by itself after the planned hours: a forgotten stop button must not turn into a longer fast.
public struct FastingSpan: Equatable, Sendable {
    public var start: Date
    public var plan: FastingPlan
    /// When the person stopped it; nil while it runs, and when it ran to its planned end.
    public var stoppedAt: Date?

    public init(start: Date, plan: FastingPlan, stoppedAt: Date? = nil) {
        self.start = start
        self.plan = plan
        self.stoppedAt = stoppedAt
    }

    public var plannedEnd: Date { start.addingTimeInterval(plan.seconds) }
    public var end: Date { max(start, min(stoppedAt ?? plannedEnd, plannedEnd)) }

    public func isRunning(at now: Date) -> Bool { stoppedAt == nil && now < plannedEnd }

    /// Never more than planned.
    public func elapsed(at now: Date) -> TimeInterval { max(0, min(now, end).timeIntervalSince(start)) }
    public func progress(at now: Date) -> Double { elapsed(at: now) / plan.seconds }

    /// The start times that can be chosen for a running fast: it must still be running, and not reach into the one before.
    public func startRange(now: Date, previousEnd: Date?) -> ClosedRange<Date> {
        let earliest = now.addingTimeInterval(60 - plan.seconds)
        return min(max(earliest, previousEnd ?? earliest), now)...now
    }

    /// "14 h", "9 h 20 min", "5 min".
    public static func text(_ seconds: TimeInterval) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded(.down))
        let (h, m) = (minutes / 60, minutes % 60)
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }
}

public enum FastingRules {
    /// Fasting can cause low blood sugar with insulin or some tablets, and these change how the body copes without food.
    public static let askDoctorConditions: Set<String> = ["t2_diabetes", "ckd", "liver"]
    public static let maxHoursPerDay = 16

    /// The person's conditions that need a doctor's yes first.
    public static func askDoctor(_ conditions: [String]) -> [String] {
        conditions.filter(askDoctorConditions.contains).sorted()
    }

    /// When a fast of this length may start: now, or later when it would add up to more than 16 hours in one day with the
    /// fasts before it. Otherwise one started right after another would make a day without food.
    public static func earliestStart(_ plan: FastingPlan, after past: [FastingSpan], now: Date) -> Date {
        func fasted(startingAt start: Date) -> TimeInterval {
            let end = start.addingTimeInterval(plan.seconds)
            let dayBefore = end.addingTimeInterval(-86_400)
            return plan.seconds + past.reduce(0) { sum, fast in
                sum + max(0, min(fast.end, start).timeIntervalSince(max(fast.start, dayBefore)))
            }
        }
        let limit = Double(maxHoursPerDay) * 3600
        var start = now
        // A day later nothing from before can count any more.
        while fasted(startingAt: start) > limit, start < now.addingTimeInterval(86_400) { start.addTimeInterval(60) }
        return start
    }

    /// Food at this time breaks the fast. Water, black coffee and plain tea don't.
    public static func breaksFast(_ fast: FastingSpan, foodAt date: Date, kcal: Double) -> Bool {
        kcal >= 10 && date > fast.start && date < fast.end
    }
}
