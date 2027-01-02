import Foundation

/// Tools that could do harm to some people, so they aren't offered to everyone.
public enum BodyTool: Sendable { case fasting, progressPhotos }

/// Why a tool isn't offered.
public enum BodyToolBlock: Equatable, Sendable {
    /// Age, height or weight is missing, so nobody can tell whether it's safe.
    case profileIncomplete
    case pregnancy, under18, type1Diabetes, underweight
    case caution(WeightPlanAnalysis.Caution)

    /// Nil when the tool may be offered. `cautions` are those of `WeightPlanAnalysis`; without them only the profile is checked.
    public static func find(for tool: BodyTool, stats: BodyStats, conditions: [String],
                            cautions: [WeightPlanAnalysis.Caution] = [], now: Date = Date()) -> BodyToolBlock? {
        if conditions.contains("pregnancy") { return .pregnancy }
        let age = TargetCalculator.age(stats, now: now)
        if let age, age < 18 { return .under18 }
        if tool == .fasting, conditions.contains("t1_diabetes") { return .type1Diabetes }
        guard age != nil, let cm = stats.heightCm, cm > 0, let kg = stats.weightKg, kg > 0 else { return .profileIncomplete }
        if kg / (cm / 100 * cm / 100) < WeightPlanAnalysis.underweightBMI { return .underweight }
        return cautions.first.map(BodyToolBlock.caution)
    }

    /// `format` writes a kg value in the reader's unit.
    public func text(for tool: BodyTool, format: (Double) -> String) -> String {
        let name = tool == .fasting ? "The fasting timer" : "Progress photos"
        let verb = tool == .fasting ? "isn't" : "aren't"
        switch self {
        case .profileIncomplete:
            return "\(name) \(verb) right for everyone. Add your birth date, height and weight in Profile & Goals first, so NutraVision can check."
        case .pregnancy:
            return tool == .fasting
                ? "You and your baby need regular meals during pregnancy, so the fasting timer isn't offered. Your doctor or midwife can help with eating and blood sugar."
                : "Bodies are meant to change during pregnancy, so progress photos aren't offered."
        case .under18:
            return "\(name) \(verb) offered under 18, because bodies are still growing. Your doctor can help with any question about food or weight."
        case .type1Diabetes:
            return "Fasting with type 1 diabetes can cause dangerous low blood sugar or ketoacidosis, so the fasting timer isn't offered. If you need to fast, plan it with your diabetes team."
        case .underweight:
            return "\(name) \(verb) offered because your weight is below the range that is healthy for most adults. Your doctor or dietitian can tell you what your body needs."
        case .caution(let caution):
            return "\(name) \(verb) offered right now. " + caution.text(forDoctor: false, format: format)
        }
    }
}
