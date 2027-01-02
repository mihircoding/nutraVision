import Foundation

/// How body lengths are shown and typed. Centimeters are always what is stored.
public enum LengthUnit: String, CaseIterable, Sendable {
    case cm, inch = "in"

    public static let storageKey = "units.length"
    private static let cmPerInch = 2.54

    public static func standard(for system: Locale.MeasurementSystem) -> LengthUnit { system == .us ? .inch : .cm }
    public static var localDefault: LengthUnit { standard(for: Locale.current.measurementSystem) }

    public var spokenName: String { self == .cm ? "centimeters" : "inches" }
    public func value(fromCm cm: Double) -> Double { self == .cm ? cm : cm / Self.cmPerInch }
    public func cm(from value: Double) -> Double { self == .cm ? value : value * Self.cmPerInch }
}

public enum MeasurementKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case waist, hip, chest, arm, thigh, neck
    case bodyFat = "body_fat"

    public var id: String { rawValue }

    public var title: String { self == .bodyFat ? "Body fat" : rawValue.capitalized }

    /// What is stored: centimeters, or percent for body fat. The database has the same bounds.
    public var range: ClosedRange<Double> { self == .bodyFat ? 2...75 : 10...300 }

    public func symbol(_ unit: LengthUnit) -> String { self == .bodyFat ? "%" : unit.rawValue }
    public func spokenUnit(_ unit: LengthUnit) -> String { self == .bodyFat ? "percent" : unit.spokenName }

    /// The stored value in the unit shown.
    public func shown(_ stored: Double, _ unit: LengthUnit) -> Double { self == .bodyFat ? stored : unit.value(fromCm: stored) }

    /// What someone typed as the value to store; nil when it can't be right.
    public func parse(_ text: String, _ unit: LengthUnit) -> Double? {
        guard let typed = NumberInput.parse(text, in: 0...1_000) else { return nil }
        let stored = self == .bodyFat ? typed : unit.cm(from: typed)
        return range.contains(stored) ? stored : nil
    }

    /// "92.5 cm", "36.4 in", "28.0%"
    public func format(_ stored: Double, _ unit: LengthUnit) -> String {
        let number = shown(stored, unit).formatted(.number.precision(.fractionLength(1)))
        return self == .bodyFat ? "\(number)%" : "\(number) \(unit.rawValue)"
    }
}
