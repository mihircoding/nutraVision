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
}
