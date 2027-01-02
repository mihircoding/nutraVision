import XCTest

/// The links behind the widgets' buttons: each opens its add screen, and one that asks for more opens nothing.
final class AddLinkTests: XCTestCase {
    private let app = XCUIApplication()

    func testLinksOpenAScreenAndNothingElse() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        app.open(URL(string: "nutravision://add/barcode")!)
        let scanner = app.navigationBars["Scan barcode"]
        XCTAssertTrue(scanner.waitForExistence(timeout: 45), "the barcode link didn't open the scanner")
        scanner.buttons["Cancel"].tap()
        let add = app.navigationBars["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.buttons["Close"].tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 10))

        app.open(URL(string: "nutravision://add/food?kcal=500")!)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 45))
        XCTAssertFalse(add.waitForExistence(timeout: 4), "a link with extras must be refused")
    }

    private func signInAsMaria() {
        let tabs = app.tabBars.firstMatch
        let welcome = app.buttons["Create account"]
        let signOut = app.buttons["Sign out"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !tabs.exists && !welcome.exists && !signOut.exists { sleep(1) }
        if tabs.exists && tabs.buttons["Dashboard"].exists { return }  // a patient from another test
        if tabs.exists {
            tabs.buttons["More"].tap()
            for _ in 0..<6 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
        }
        if !welcome.exists { signOut.tap() }
        XCTAssertTrue(welcome.waitForExistence(timeout: 90))
        app.buttons["Sign in"].tap()
        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.enter("maria@nutravision.demo")  // supabase/seed.sql
        app.secureTextFields["Password"].enter(DemoAccount.password)
        XCTAssertTrue(RelaunchTests.submitSignIn(in: app), "sign-in did not reach the tab bar, even after a retry")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for notNow in [app.buttons["Not Now"], springboard.buttons["Not Now"]]  // iOS offers to save the password
        where notNow.waitForExistence(timeout: 4) { notNow.tap() }
    }
}
