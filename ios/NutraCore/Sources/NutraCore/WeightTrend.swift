import Foundation

/// Weigh-ins smoothed so that a salty dinner doesn't look like a change.
public struct WeightTrend: Equatable, Sendable {
    public struct Point: Equatable, Sendable, Identifiable {
        public let at: Date
        public let kg: Double
        public var id: Date { at }
    }

    /// Kilograms a week, with the range the weigh-ins allow.
    public struct Pace: Equatable, Sendable {
        public let kgPerWeek: Double
        public let range: ClosedRange<Double>
    }

    /// One point per day with a weigh-in, oldest first.
    public let points: [Point]
    /// Nil with too few recent weigh-ins.
    public let pace: Pace?

    public static let paceDays = 28
    /// Pounds of water come and go; weigh-ins that happen to line up don't make the pace certain.
    private static let dailyNoiseKg = 0.3
    private static let bandwidthDays = 10.0
    private static let day = 86_400.0

    public var latest: Point? { points.last }

    public init(_ weighIns: [WeighIn], now: Date, calendar: Calendar = .current) {
        let usable = weighIns.filter { $0.at <= now && $0.kg > 0 }
        let byDay = Dictionary(grouping: usable) { calendar.startOfDay(for: $0.at) }
        let daily = byDay.values.map(Self.middle(of:)).sorted { $0.at < $1.at }
        points = daily.map { Point(at: $0.at, kg: Self.smoothed(at: $0.at, in: daily)) }
        pace = Self.pace(daily, now: now)
    }

    /// A day's weigh-ins as one.
    private static func middle(of weighIns: [WeighIn]) -> Point {
        let count = Double(weighIns.count)
        let time: Double = weighIns.map(\.at.timeIntervalSince1970).reduce(0, +)
        let kg: Double = weighIns.map(\.kg).reduce(0, +)
        return Point(at: Date(timeIntervalSince1970: time / count), kg: kg / count)
    }

    /// The weighted least-squares line through (x, y): its value at x = 0, its slope and the spread of x around its mean.
    private static func line(_ x: [Double], _ y: [Double], weights w: [Double]) -> (at0: Double, slope: Double, spread: Double) {
        var total = 0.0, sumX = 0.0, sumY = 0.0
        for i in x.indices {
            total += w[i]
            sumX += w[i] * x[i]
            sumY += w[i] * y[i]
        }
        let meanX = sumX / total, meanY = sumY / total
        var spread = 0.0, shared = 0.0
        for i in x.indices {
            let dx = x[i] - meanX
            spread += w[i] * dx * dx
            shared += w[i] * dx * (y[i] - meanY)
        }
        // All on one day, or as good as: no slope to speak of.
        guard spread > 0.01 else { return (meanY, 0, spread) }
        let slope = shared / spread
        return (meanY - slope * meanX, slope, spread)
    }

    /// A line fitted around the day, near weigh-ins counting most. Unlike a running average it doesn't lag behind.
    private static func smoothed(at date: Date, in daily: [Point]) -> Double {
        let x: [Double] = daily.map { $0.at.timeIntervalSince(date) / day }
        let w: [Double] = x.map { exp(-$0 * $0 / (2 * bandwidthDays * bandwidthDays)) }
        return line(x, daily.map(\.kg), weights: w).at0
    }

    /// The slope of the last four weeks. Needs three days with weigh-ins, two weeks apart, the newest at most two weeks old.
    private static func pace(_ daily: [Point], now: Date) -> Pace? {
        guard let last = daily.last, now.timeIntervalSince(last.at) <= 14 * day else { return nil }
        let recent = daily.filter { last.at.timeIntervalSince($0.at) <= (Double(paceDays) + 0.5) * day }
        guard recent.count >= 3, let first = recent.first, last.at.timeIntervalSince(first.at) >= 13.5 * day else { return nil }
        let weeks: [Double] = recent.map { $0.at.timeIntervalSince(last.at) / (7 * day) }
        let fit = line(weeks, recent.map(\.kg), weights: weeks.map { _ in 1 })
        var errors = 0.0
        for (x, point) in zip(weeks, recent) {
            let miss = point.kg - (fit.at0 + fit.slope * x)
            errors += miss * miss
        }
        let noise = max((errors / Double(recent.count - 2)).squareRoot(), dailyNoiseKg)
        let margin = noise / fit.spread.squareRoot()
        return Pace(kgPerWeek: fit.slope, range: (fit.slope - margin)...(fit.slope + margin))
    }
}
