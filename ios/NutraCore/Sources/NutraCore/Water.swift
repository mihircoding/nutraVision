import Foundation

/// How drinks are shown. Milliliters are always what is stored.
public enum VolumeUnit: String, CaseIterable, Sendable {
    case ml, flOz

    public static let storageKey = "units.volume"
    private static let mlPerFlOz = 29.5735295625

    public var symbol: String { self == .ml ? "ml" : "fl oz" }
    public var spokenName: String { self == .ml ? "milliliters" : "fluid ounces" }

    public func value(fromMl ml: Double) -> Double { self == .ml ? ml : ml / Self.mlPerFlOz }
    public func ml(from value: Double) -> Double { self == .ml ? value : value * Self.mlPerFlOz }

    /// "250", "8", "8.5"
    public func number(ml: Double) -> String {
        let places = self == .ml ? 0 : 1
        return value(fromMl: ml).formatted(.number.precision(.fractionLength(0...places)).grouping(.never))
    }

    public func format(ml: Double) -> String { "\(number(ml: ml)) \(symbol)" }
    public func spoken(ml: Double) -> String { "\(number(ml: ml)) \(spokenName)" }
}

/// What a day's drinks are measured against.
public enum WaterAim: Equatable, Sendable {
    case none
    case goal(Double)
    /// From the care team. Never something to reach.
    case limit(Double)
    /// Too much can be harmful with this condition, and no limit is set: a goal isn't offered.
    case askCareTeam

    public static let limitedConditions: Set<String> = ["heart_disease", "ckd", "liver"]
    /// Drinking far more than this in a day can be dangerous too.
    public static let goalMl: ClosedRange<Double> = 500...4000

    public init(limitMl: Double?, goalMl: Double?, conditions: [String]) {
        if let limitMl, limitMl > 0 {
            self = .limit(limitMl)
        } else if !Self.limitedConditions.isDisjoint(with: conditions) {
            self = .askCareTeam
        } else if let goalMl {
            self = .goal(goalMl)
        } else {
            self = .none
        }
    }
}

/// The quick-add buttons.
public enum WaterSizes {
    public static let standard = [150, 250, 500]
    public static let range = 10...2000
    public static let most = 6

    /// Sorted, without doubles or sizes that can't be right; the standard ones when nothing is left.
    public static func cleaned(_ sizes: [Int]) -> [Int] {
        let usable = Set(sizes.filter(range.contains)).sorted().prefix(most)
        return usable.isEmpty ? standard : Array(usable)
    }
}

/// The last seven local days of drinks, today last.
public struct WaterWeek: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let day: Date
        /// Zero when nothing was logged.
        public let ml: Double
        public var id: Date { day }
    }

    public let days: [Day]

    public init(_ drinks: [(at: Date, ml: Double)], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let byDay = Dictionary(grouping: drinks) { calendar.startOfDay(for: $0.at) }
        days = (0..<7).reversed().compactMap { back in
            // From noon: a day when clocks change can lack its first hour.
            guard let noon = calendar.date(byAdding: .hour, value: 12, to: today),
                  let date = calendar.date(byAdding: .day, value: -back, to: noon) else { return nil }
            let day = calendar.startOfDay(for: date)
            return Day(day: day, ml: (byDay[day] ?? []).reduce(0) { $0 + $1.ml })
        }
    }

    public var logged: [Day] { days.filter { $0.ml > 0 } }

    /// Over the days with a drink logged.
    public var averageMl: Double? { logged.isEmpty ? nil : logged.reduce(0) { $0 + $1.ml } / Double(logged.count) }

    public func summary(_ aim: WaterAim) -> String? {
        func count(_ n: Int) -> String { "\(n) of \(logged.count) logged day\(logged.count == 1 ? "" : "s")" }
        guard !logged.isEmpty else { return nil }
        switch aim {
        case .limit(let limit): return "Over your limit on \(count(logged.filter { $0.ml > limit }.count))"
        case .goal(let goal): return "Goal reached on \(count(logged.filter { $0.ml >= goal }.count))"
        case .none, .askCareTeam: return nil
        }
    }
}
