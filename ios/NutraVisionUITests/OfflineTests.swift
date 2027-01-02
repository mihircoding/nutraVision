import XCTest

/// Logs a drink without a connection, and sees it sync once there is one.
final class OfflineTests: XCTestCase {
    private let app = XCUIApplication()

    func testDrinkLoggedOfflineSyncsLater() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()
        app.tabBars.firstMatch.buttons["Dashboard"].tap()
        XCTAssertTrue(app.buttons["Diary"].waitForExistence(timeout: 20))
        sleep(6)  // the copy for offline use is fetched after the Dashboard has loaded

        app.terminate()
        app.launchArguments.append("-NVOffline")  // see DiarySync.checkTestConnection
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30), "the app didn't open without a connection")
        let status = app.buttons["sync-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 20), "nothing says that there is no connection")

        let drink = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' AND (label CONTAINS 'milliliters' OR label CONTAINS 'ounces')")).firstMatch
        scrollTo(drink).tap()
        let waiting = app.buttons.matching(NSPredicate(format: "identifier == 'sync-status' AND label CONTAINS '1 change waiting'")).firstMatch
        XCTAssertTrue(waiting.waitForExistence(timeout: 15), "the drink isn't shown as waiting")

        app.terminate()
        app.launchArguments.removeAll { $0 == "-NVOffline" }
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30))
        sleep(2)  // the line can only go once the app has asked the server
        XCTAssertTrue(status.waitForNonExistence(timeout: 30), "the drink didn't sync")
    }

    private func scrollTo(_ element: XCUIElement) -> XCUIElement {
        _ = element.waitForExistence(timeout: 10)
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        return element
    }

    private func openMore() {
        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        for _ in 0..<3 where !app.navigationBars["More"].exists {
            app.tabBars.firstMatch.buttons["More"].tap()
            _ = app.navigationBars["More"].waitForExistence(timeout: 5)
        }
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
