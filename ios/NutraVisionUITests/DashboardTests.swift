import XCTest

/// Arranges the dashboard, puts it back, then opens a nutrient to see which foods it came from.
final class DashboardTests: XCTestCase {
    private let app = XCUIApplication()

    func testArrangeCardsAndNutrientDetail() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()
        app.tabBars.firstMatch.buttons["Dashboard"].tap()

        openEditor()
        scrollTo(app.buttons["Add Meal goals"].firstMatch).tap()
        app.navigationBars["Edit dashboard"].buttons["Done"].tap()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Meal goals'")).firstMatch
        scrollTo(card)
        XCTAssertTrue(card.exists, "the added card isn't on the dashboard")

        openEditor()
        scrollTo(app.buttons["Reset to recommended"].firstMatch).tap()
        app.navigationBars["Edit dashboard"].buttons["Done"].tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "resetting kept the added card")

        let protein = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Protein'")).firstMatch
        for _ in 0..<4 where !(protein.exists && protein.isHittable) { app.swipeDown() }
        scrollTo(protein).tap()
        XCTAssertTrue(app.navigationBars["Protein"].waitForExistence(timeout: 10), "the nutrient didn't open")
        app.buttons["Last 7 days"].tap()
        XCTAssertTrue(app.staticTexts["Where it came from"].waitForExistence(timeout: 15), "no foods listed for the week")
    }

    private func openEditor() {
        let edit = app.navigationBars["Dashboard"].buttons["Edit dashboard"]
        XCTAssertTrue(edit.waitForExistence(timeout: 20))
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit dashboard"].waitForExistence(timeout: 5))
    }

    @discardableResult
    private func scrollTo(_ element: XCUIElement) -> XCUIElement {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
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
            for _ in 0..<4 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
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
