import XCTest

/// The demo accounts in supabase/seed.sql, on the local test backend (supabase/local/server.mjs).
/// The live project's demo accounts have a different password.
enum DemoAccount {
    static let password = "demo1234"
}

extension XCUIElement {
    /// Types into a field, tapping again until it has the keyboard: a tap while a screen slides in can miss.
    func enter(_ text: String) {
        for _ in 0..<5 {
            tap()
            if (value(forKey: "hasKeyboardFocus") as? Bool) == true { break }
            usleep(500_000)
        }
        typeText(text)
    }
}
