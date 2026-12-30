import Foundation

/// How body weight is shown and typed. Kilograms are always what is stored.
public enum WeightUnit: String, CaseIterable, Sendable {
    case kg, lb

    /// The saved preference; until the user picks one, `localDefault` applies.
    public static let storageKey = "units.weight"
    private static let kgPerLb = 0.45359237

    /// Pounds where people weigh themselves in pounds, kilograms everywhere else.
    public static func standard(for system: Locale.MeasurementSystem) -> WeightUnit { system == .us ? .lb : .kg }
    public static var localDefault: WeightUnit { standard(for: Locale.current.measurementSystem) }

    public func value(fromKg kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerLb }
    public func kg(from value: Double) -> Double { self == .kg ? value : value * Self.kgPerLb }

    /// "82.0 kg" or "180.8 lb".
    public func format(kg: Double) -> String {
        "\(value(fromKg: kg).formatted(.number.precision(.fractionLength(1)))) \(rawValue)"
    }

    /// For VoiceOver labels.
    public var spokenName: String { self == .kg ? "kilograms" : "pounds" }
}

/// How height is typed. Centimeters are always what is stored.
public enum HeightUnit: String, CaseIterable, Sendable {
    case cm, ftIn

    public static let storageKey = "units.height"

    public static func standard(for system: Locale.MeasurementSystem) -> HeightUnit { system == .us ? .ftIn : .cm }
    public static var localDefault: HeightUnit { standard(for: Locale.current.measurementSystem) }

    private static let cmPerInch = 2.54

    public static func cm(feet: Double, inches: Double) -> Double { (feet * 12 + inches) * cmPerInch }

    /// Rounded to a tenth of an inch before splitting, so 6 ft doesn't come back as 5 ft 12 in.
    public static func feetAndInches(cm: Double) -> (feet: Double, inches: Double) {
        let tenths = (cm / cmPerInch * 10).rounded()
        let feet = (tenths / 120).rounded(.down)
        return (feet, (tenths - feet * 120) / 10)
    }
}
