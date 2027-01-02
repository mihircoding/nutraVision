import NutraCore
import SwiftUI

/// How much of a food: servings, and grams when the serving has a weight. 10 g of butter can't be reached in quarter servings.
struct AmountFields: View {
    @Binding var servings: Double
    /// False while the grams aren't a number; `servings` then keeps its last value.
    @Binding var isValid: Bool
    let servingDesc: String
    /// Nil when unknown.
    let each: Double?
    @State private var gramsText: String

    init(servings: Binding<Double>, isValid: Binding<Bool>, servingDesc: String, servingGrams: Double?) {
        _servings = servings
        _isValid = isValid
        self.servingDesc = servingDesc
        each = servingGrams.flatMap { $0 > 0 ? $0 : nil }
        _gramsText = State(initialValue: Self.text(grams: each.map { $0 * servings.wrappedValue }))
    }

    private static func text(grams: Double?) -> String {
        grams.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) } ?? ""
    }

    private var measure: String { AmountUnit.of(servingDesc: servingDesc) }

    private var stepped: Binding<Double> {
        Binding(get: { servings }, set: { new in
            servings = new
            gramsText = Self.text(grams: each.map { $0 * new })
            isValid = true
        })
    }

    private var typedGrams: Binding<String> {
        Binding(get: { gramsText }, set: { new in
            guard new != gramsText, let each else { return }
            gramsText = new
            let grams = NumberInput.parse(new, in: NumberInput.grams).flatMap { $0 > 0 ? $0 : nil }
            isValid = grams != nil
            if let grams { servings = grams / each }
        })
    }

    var body: some View {
        Stepper(value: stepped, in: min(0.25, servings)...max(50, servings), step: 0.25) {
            Text("Servings: \(servings.formatted(.number.precision(.fractionLength(0...2))))")
        }
        if each != nil {
            HStack {
                Text("Amount")
                Spacer()
                TextField(measure, text: typedGrams)
                    .keyboardType(.decimalPad).multilineTextAlignment(.trailing).numberFieldWidth(80)
                    .accessibilityLabel(measure == "ml" ? "Amount in milliliters" : "Amount in grams")
                Text(measure).foregroundStyle(.secondary)
            }
        }
    }
}
