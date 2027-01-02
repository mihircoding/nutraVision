import Foundation

/// What a day's food is measured against.
public struct IntakePlan: Equatable, Sendable {
    public var targets: Targets
    public var mineralLimits: MineralLimits
    public var conditions: [String]
    /// Averages under this are never presented as a success.
    public var minimumKcal: Double
    /// Calorie goals that differ by weekday; nil when each day's is `targets.kcal`, the average.
    public var dayGoals: DayGoals?

    /// `doctorKcal` is a calorie target set by the person's doctor, who may have a reason to go below the usual minimum.
    public init(targets: Targets, mineralLimits: MineralLimits = .none, conditions: [String] = [], sex: Sex,
                doctorKcal: Double? = nil) {
        self.targets = targets
        self.mineralLimits = mineralLimits
        self.conditions = conditions
        let usual = TargetCalculator.minimumKcal(sex: sex)
        minimumKcal = min(usual, doctorKcal ?? usual)
    }

    /// The nutrients to show: potassium and phosphorus only with a limit from the care team.
    public var nutrients: [TrendNutrient] {
        TrendNutrient.allCases.filter { nutrient in
            guard let mineral = nutrient.mineral else { return true }
            return mineralLimits[mineral] != nil
        }
    }

    /// Kidney disease turns the protein target into a limit.
    public func aim(_ nutrient: TrendNutrient) -> TrendNutrient.Aim {
        switch nutrient {
        case .calories, .carbs, .fat: return .goal
        case .protein: return conditions.contains("ckd") ? .limit : .atLeast
        case .fiber: return .atLeast
        case .satFat, .sodium, .potassium, .phosphorus: return .limit
        case .sugar: return .none
        }
    }

    public func target(_ nutrient: TrendNutrient) -> Double? {
        let value: Double?
        switch nutrient {
        case .calories: value = targets.kcal
        case .protein: value = targets.proteinG
        case .carbs: value = targets.carbsG
        case .fat: value = targets.fatG
        case .satFat: value = targets.satFatG
        case .sodium: value = targets.sodiumMg
        case .fiber: value = targets.fiberG
        case .sugar: value = nil
        case .potassium: value = mineralLimits.potassiumMg
        case .phosphorus: value = mineralLimits.phosphorusMg
        }
        return value.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Whether one day met the target; nil without a target or when no food that day lists the nutrient.
    /// `day` is which one, for a calorie goal that differs by weekday.
    public func isMet(_ nutrient: TrendNutrient, by total: Nutrients, exerciseKcal: Double = 0, on day: Date? = nil,
                      calendar: Calendar = .current) -> Bool? {
        guard let target = target(nutrient), let value = nutrient.value(in: total) else { return nil }
        switch aim(nutrient) {
        case .goal:
            if nutrient == .calories {
                let goal = day.flatMap { dayGoals?.kcal(on: $0, calendar: calendar) } ?? target
                return DayStatus.classify(kcal: value, goal: goal + exerciseKcal) == .near
            }
            return abs(value - target) <= target * 0.2
        case .atLeast: return value >= target * 0.9
        case .limit: return value <= target
        case .none: return nil
        }
    }

    /// The average of at least three logged days is under the minimum.
    public func isLow(_ days: [LoggedDay]) -> Bool {
        guard days.count >= 3, let average = TrendNutrient.calories.average(of: days) else { return false }
        return average < minimumKcal
    }

    /// Kind, without a number to compete with.
    public static func lowIntakeNote(forDoctor: Bool) -> String {
        forDoctor
            ? "Average calories on logged days are under the app's safe minimum. Some food may not have been logged."
            : "The food logged adds up to less than most people need in a day. Some of it may not have been logged. "
                + "If you are eating this little, please talk to your doctor or dietitian. If food or weight is on your mind "
                + "a lot, they can help with that too."
    }
}

public enum TrendNutrient: String, CaseIterable, Sendable, Identifiable {
    case calories, protein, carbs, fat, satFat, sodium, fiber, sugar, potassium, phosphorus

    /// What the target means: come close to it, reach it, or stay under it.
    public enum Aim: Sendable { case goal, atLeast, limit, none }

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .satFat: return "Saturated fat"
        default: return rawValue.capitalized
        }
    }

    public var unit: String {
        switch self {
        case .calories: return "kcal"
        case .sodium, .potassium, .phosphorus: return "mg"
        default: return "g"
        }
    }

    public var mineral: Mineral? { self == .potassium ? .potassium : self == .phosphorus ? .phosphorus : nil }

    public func value(in total: Nutrients) -> Double? {
        switch self {
        case .calories: return total.kcal
        case .protein: return total.proteinG
        case .carbs: return total.carbsG
        case .fat: return total.fatG
        case .satFat: return total.satFatG
        case .sodium: return total.sodiumMg
        case .fiber: return total.fiberG
        case .sugar: return total.sugarG
        case .potassium: return total.potassiumMg
        case .phosphorus: return total.phosphorusMg
        }
    }

    /// The mean over logged days only; nil when there are none.
    public func average(of days: [LoggedDay]) -> Double? {
        let values = days.compactMap { value(in: $0.total) }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// "1,480 kcal", "22 g".
    public func format(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0)))) \(unit)"
    }
}
