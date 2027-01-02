import Foundation

public struct Nutrients: Codable, Equatable, Sendable {
    public var kcal: Double
    public var proteinG: Double
    public var carbsG: Double
    public var fatG: Double
    public var satFatG: Double
    public var sodiumMg: Double
    public var fiberG: Double
    public var sugarG: Double
    /// Nil when the food doesn't list it, as many labels don't. In a sum: the foods that do. See `MineralIntake`.
    public var potassiumMg: Double?
    public var phosphorusMg: Double?

    public init(kcal: Double = 0, proteinG: Double = 0, carbsG: Double = 0, fatG: Double = 0,
                satFatG: Double = 0, sodiumMg: Double = 0, fiberG: Double = 0, sugarG: Double = 0,
                potassiumMg: Double? = nil, phosphorusMg: Double? = nil) {
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.satFatG = satFatG
        self.sodiumMg = sodiumMg
        self.fiberG = fiberG
        self.sugarG = sugarG
        self.potassiumMg = potassiumMg
        self.phosphorusMg = phosphorusMg
    }

    public static let zero = Nutrients()

    enum CodingKeys: String, CodingKey {
        case kcal
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case satFatG = "sat_fat_g"
        case sodiumMg = "sodium_mg"
        case fiberG = "fiber_g"
        case sugarG = "sugar_g"
        case potassiumMg = "potassium_mg"
        case phosphorusMg = "phosphorus_mg"
    }

    public static func + (l: Nutrients, r: Nutrients) -> Nutrients {
        Nutrients(kcal: l.kcal + r.kcal, proteinG: l.proteinG + r.proteinG, carbsG: l.carbsG + r.carbsG,
                  fatG: l.fatG + r.fatG, satFatG: l.satFatG + r.satFatG, sodiumMg: l.sodiumMg + r.sodiumMg,
                  fiberG: l.fiberG + r.fiberG, sugarG: l.sugarG + r.sugarG,
                  potassiumMg: known(l.potassiumMg, r.potassiumMg), phosphorusMg: known(l.phosphorusMg, r.phosphorusMg))
    }

    private static func known(_ l: Double?, _ r: Double?) -> Double? {
        l == nil && r == nil ? nil : (l ?? 0) + (r ?? 0)
    }

    public func scaled(by factor: Double) -> Nutrients {
        Nutrients(kcal: kcal * factor, proteinG: proteinG * factor, carbsG: carbsG * factor,
                  fatG: fatG * factor, satFatG: satFatG * factor, sodiumMg: sodiumMg * factor,
                  fiberG: fiberG * factor, sugarG: sugarG * factor,
                  potassiumMg: potassiumMg.map { $0 * factor }, phosphorusMg: phosphorusMg.map { $0 * factor })
    }

    /// For a database without the columns for them.
    public var withoutMinerals: Nutrients {
        var out = self
        out.potassiumMg = nil
        out.phosphorusMg = nil
        return out
    }

    public var netCarbsG: Double { max(carbsG - fiberG, 0) }
}

extension Sequence where Element == Nutrients {
    public func sum() -> Nutrients { reduce(Nutrients.zero, +) }
}
