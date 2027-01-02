import SwiftUI
import UIKit

enum Keyboard {
    /// Closes the keyboard and waits for the number being typed to reach its binding. Call it before saving a
    /// form with `TextField(value:format:)` fields, or a Save tapped with the keyboard open sends the old number.
    @MainActor static func commit() async {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        try? await Task.sleep(for: .milliseconds(100))
    }
}

extension View {
    /// A "Done" button above the keyboard. Number pads have no Return key, and a TextField bound with
    /// `value:format:` only saves its value on Return or when it loses focus, so without this a form's
    /// Next/Save can stay disabled after the last number is typed.
    func keyboardDoneButton() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }

    /// The width of a number field: `width` at the usual text size, and wider with larger text, so the digits still fit.
    func numberFieldWidth(_ width: Double) -> some View { modifier(NumberFieldWidth(width: width)) }
}

private struct NumberFieldWidth: ViewModifier {
    let width: Double
    @ScaledMetric(relativeTo: .body) private var scale = 1.0

    // Up to double: the label beside it needs room too.
    func body(content: Content) -> some View { content.frame(width: width * min(max(scale, 1), 2)) }
}
