import XCTest

/// Sets a water goal from the Dashboard, then logs a waist measurement.
final class BodyToolsTests: XCTestCase {
    private let app = XCUIApplication()

    func testWaterGoalAndMeasurement() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        // Water
        app.tabBars.firstMatch.buttons["Dashboard"].tap()
        let fluids = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Water & fluids'")).firstMatch
        scrollTo(fluids).tap()
        XCTAssertTrue(app.navigationBars["Water & fluids"].waitForExistence(timeout: 10), "the water screen didn't open")
        scrollTo(app.buttons["Change goal and drink sizes"].firstMatch).tap()
        let goal = app.textFields["Daily goal in milliliters"]
        XCTAssertTrue(goal.waitForExistence(timeout: 10))
        let old = goal.value as? String ?? ""
        goal.enter(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + "1800")
        app.navigationBars["Water settings"].buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Your goal: 1800 ml a day"].waitForExistence(timeout: 20), "the goal wasn't saved")

        // Measurements
        openMore()
        scrollTo(app.buttons["Weight history"].firstMatch).tap()
        XCTAssertTrue(app.navigationBars["Weight"].waitForExistence(timeout: 10))  // More has a link with the same name
        let link = app.buttons["Body measurements"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let log = app.navigationBars["Measurements"].buttons["Log measurements"]
        XCTAssertTrue(log.waitForExistence(timeout: 10))
        log.tap()
        let waist = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Waist in'")).firstMatch
        XCTAssertTrue(waist.waitForExistence(timeout: 10))
        waist.enter("36")
        app.navigationBars["Log measurements"].buttons["Save"].tap()
        let value = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '36.0 '")).firstMatch
        XCTAssertTrue(value.waitForExistence(timeout: 20), "the measurement isn't listed")
    }

    private func openMore() {
        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        for _ in 0..<3 where !app.navigationBars["More"].exists {
            app.tabBars.firstMatch.buttons["More"].tap()
            _ = app.navigationBars["More"].waitForExistence(timeout: 5)
        }
    }

    @discardableResult
    private func scrollTo(_ element: XCUIElement) -> XCUIElement {
        _ = element.waitForExistence(timeout: 10)
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
    }

    private func signInAsMaria() {
        let tabs = app.tabBars.firstMatch
        let welcome = app.buttons["Create account"]
        let signOut = app.buttons["Sign out"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !tabs.exists && !welcome.exists && !signOut.exists { sleep(1) }
        if tabs.exists {  // someone from another test, who may have a fluid limit and so no goal
            openMore()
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
