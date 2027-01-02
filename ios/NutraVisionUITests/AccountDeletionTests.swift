import CryptoKit
import XCTest

/// Signs up a throwaway account, deletes it from More, and checks it can no longer sign in.
/// Runs against a backend with the real migrations (DEMO_BACKEND=1), so it exercises `delete_my_account` too.
/// A doctor account is used because it lands straight on the tabs, with no onboarding.
final class AccountDeletionTests: XCTestCase {
    private let app = XCUIApplication()

    func testDeleteAccount() throws {
        let (email, password) = try signedUpDoctor()
        try deleteAccount()

        // The account is gone, so signing in with it must fail.
        signIn(email: email, password: password)
        XCTAssertFalse(app.tabBars.firstMatch.waitForExistence(timeout: 20), "a deleted account could still sign in")
    }

    /// Turns two-step sign-in on with a real code, and checks that the password alone no longer opens the app.
    func testTwoStepSignIn() throws {
        let (email, password) = try signedUpDoctor()
        openMore("Two-step sign-in")
        let turnOn = app.buttons["Turn on"]
        XCTAssertTrue(turnOn.waitForExistence(timeout: 90), "two-step sign-in can't be turned on")
        turnOn.tap()
        let key = app.staticTexts["two-step-key"]
        for _ in 0..<3 where !key.waitForExistence(timeout: 30) { app.swipeUp() }
        let secret = key.label
        snap("70-two-step-setup")
        enterCode(Self.code(for: secret), then: "Confirm and turn on")
        XCTAssertTrue(app.buttons["Turn off"].waitForExistence(timeout: 90), "the right code didn't turn it on")
        snap("71-two-step-on")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        scrollTo(app.buttons["Sign out"]).tap()
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 90))
        signIn(email: email, password: password)
        dismissSavePassword()
        XCTAssertTrue(app.textFields["6-digit code"].waitForExistence(timeout: 90), "the password alone didn't lead to the code")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "the app opened without the code")
        snap("72-two-step-sign-in")
        enterCode("000000", then: "Continue")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Codes change every 30 seconds")).firstMatch
            .waitForExistence(timeout: 90), "a wrong code isn't explained")
        enterCode(Self.code(for: secret), then: "Continue")
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 90), "the right code didn't open the app")

        openMore("Two-step sign-in")
        XCTAssertTrue(app.buttons["Turn off"].waitForExistence(timeout: 90))
        app.buttons["Turn off"].tap()
        let confirm = app.buttons.matching(identifier: "Turn off")
        XCTAssertTrue(app.staticTexts["Turn off two-step sign-in?"].waitForExistence(timeout: 10))
        // The row behind the question has the same name, but can't be tapped while it's open.
        var answer: XCUIElement?
        for _ in 0..<10 where answer == nil {
            answer = confirm.allElementsBoundByIndex.first(where: \.isHittable)
            if answer == nil { sleep(1) }
        }
        try XCTUnwrap(answer, "no way to confirm turning it off; \(confirm.count) buttons with that name").tap()
        XCTAssertTrue(app.buttons["Turn on"].waitForExistence(timeout: 90), "turned off, but the screen still says it's on")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        try deleteAccount()
    }

    // MARK: - helpers

    /// A new doctor, signed in and on the tabs. Returns the email and password.
    private func signedUpDoctor() throws -> (String, String) {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launchArguments += ["-UITests"]  // a plain password field the test can type into
        app.launch()
        signOutIfSignedIn()

        let password = "delete-me-\(UUID().uuidString.prefix(6))"
        var email = ""
        // One retry: a request from CI's simulator sometimes stalls and never reaches the server.
        for attempt in 1...2 {
            email = "ci-delete-\(UUID().uuidString.prefix(8).lowercased())@nutravision.test"
            signUpDoctor(email: email, password: password)
            if app.tabBars.firstMatch.waitForExistence(timeout: 90) { break }
            snap("account-deletion-signup-stuck-\(attempt)")
            print("DELETE-DEBUG sign-up attempt \(attempt) did not finish:\n\(app.debugDescription)")
            guard attempt == 1 else {
                throw Stuck()
            }
            app.launch()
            signOutIfSignedIn()
        }
        dismissSavePassword()
        return (email, password)
    }

    private struct Stuck: LocalizedError { var errorDescription: String? { "sign-up did not reach the doctor tabs" } }

    private func deleteAccount() throws {
        openMore("Delete account")
        let confirm = app.buttons["Delete account and all data"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "no confirmation before deleting")
        confirm.tap()
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 90), "deleting did not return to the welcome screen")
    }

    private func signIn(email: String, password: String) {
        app.buttons["Sign in"].tap()
        let emailField = app.textFields["Email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.enter(email)
        let passwordField = app.secureTextFields["Password"]
        passwordField.enter(password)
        app.buttons.matching(identifier: "Sign in").allElementsBoundByIndex.last?.tap()
    }

    private func openMore(_ row: String) {
        app.tabBars.firstMatch.buttons["More"].tap()
        scrollTo(app.buttons[row].firstMatch).tap()
    }

    @discardableResult
    private func scrollTo(_ element: XCUIElement) -> XCUIElement {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<5 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
    }

    private func enterCode(_ code: String, then button: String) {
        let field = app.textFields["6-digit code"]
        scrollTo(field)
        // iOS's "Save Password?" sheet can slide up late and cover the screen.
        for _ in 0..<4 where !field.isHittable { dismissSavePassword() }
        XCTAssertTrue(field.isHittable, "the code field is covered; on screen: "
            + "buttons \(app.buttons.allElementsBoundByIndex.map(\.label)), alerts \(app.alerts.count), sheets \(app.sheets.count), "
            + "system buttons \(XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons.allElementsBoundByIndex.prefix(10).map(\.label))")
        field.enter(code)
        let submit = app.buttons[button]
        if !submit.isHittable { app.swipeUp() }
        submit.tap()
    }

    /// The code an authenticator app would show now for `secret` (RFC 6238).
    private static func code(for secret: String) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var bits = 0, count = 0
        var key = Data()
        for letter in secret {
            guard let value = alphabet.firstIndex(of: letter) else { continue }
            bits = (bits << 5 | value) & 0xFFFF
            count += 5
            if count >= 8 {
                count -= 8
                key.append(UInt8(truncatingIfNeeded: bits >> count))
            }
        }
        let step = withUnsafeBytes(of: UInt64(Date().timeIntervalSince1970 / 30).bigEndian) { Data($0) }
        let mac = Array(HMAC<Insecure.SHA1>.authenticationCode(for: step, using: SymmetricKey(data: key)))
        let start = Int(mac[19] & 15)
        let number = mac[start..<start + 4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) } & 0x7FFF_FFFF
        return String(format: "%06d", number % 1_000_000)
    }

    private func signUpDoctor(email: String, password: String) {
        app.buttons["Create account"].tap()
        XCTAssertTrue(app.navigationBars["Create account"].waitForExistence(timeout: 5))
        app.buttons["Doctor"].tap()
        type(email: email, password: password)
        let fullName = app.textFields["Full name"]
        fullName.enter("Deletion Test")
        let specialty = app.textFields["Specialty"]
        if specialty.exists { specialty.enter("Testing") }
        let license = app.textFields["License #"]
        if license.exists { license.enter("TEST123") }
        // The form's own button (the welcome screen's "Create account" may still be in the hierarchy).
        let submit = app.collectionViews.buttons["Create account"].firstMatch
        XCTAssertTrue(submit.waitForExistence(timeout: 5), "no Create account button in the form")
        if !submit.isEnabled {
            snap("account-deletion-form-invalid")
            print("DELETE-DEBUG form not valid:\n\(app.debugDescription)")
        }
        submit.tap()
        dismissSavePassword()  // can appear before the tabs and cover them
    }

    private func type(email: String, password: String) {
        let emailField = app.textFields["Email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.enter(email)
        let passwordField = app.secureTextFields["Password (8+ characters)"]
        passwordField.enter(password)
    }

    private func snap(_ name: String) {
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    private func dismissSavePassword() {
        let deadline = Date().addingTimeInterval(6)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        while Date() < deadline {
            for owner in [app, springboard] where owner.buttons["Not Now"].exists {
                owner.buttons["Not Now"].tap()
                return
            }
            usleep(250_000)
        }
    }

    private func signOutIfSignedIn() {
        let welcome = app.buttons["Create account"]
        let tabs = app.tabBars.firstMatch
        let signOut = app.buttons["Sign out"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !welcome.exists && !tabs.exists && !signOut.exists { usleep(250_000) }
        if !tabs.exists && signOut.exists {
            signOut.tap()  // the loading screen's
        } else if tabs.exists {
            tabs.buttons["More"].tap()
            _ = signOut.waitForExistence(timeout: 5)
            for _ in 0..<5 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
            signOut.tap()
        }
        XCTAssertTrue(welcome.waitForExistence(timeout: 15))
    }
}
