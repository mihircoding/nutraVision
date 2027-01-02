import XCTest

/// Logs a dangerous blood pressure without a connection: the advice is there at once, and the reading syncs exactly once.
final class OfflineReadingsTests: XCTestCase {
    private let app = XCUIApplication()

    func testReadingLoggedOfflineShowsAdviceAndSyncsOnce() throws {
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
        XCTAssertTrue(app.buttons["sync-status"].waitForExistence(timeout: 30), "nothing says that there is no connection")
        openVitals()
        app.navigationBars["Vitals"].buttons["Log a reading"].tap()
        let kind = app.buttons["Blood pressure"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.tap()
        let systolic = app.textFields["Systolic in millimeters of mercury"]
        XCTAssertTrue(systolic.waitForExistence(timeout: 5))
        systolic.enter("187")
        app.textFields["Diastolic in millimeters of mercury"].enter("97")
        let done = app.toolbars.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }  // the advice sits under the keyboard
        XCTAssertTrue(text("Wait 5 minutes and measure again").waitForExistence(timeout: 5), "no advice without a connection")
        XCTAssertTrue(text("your care team won't see this").exists, "nothing says that nobody was told")
        app.navigationBars.buttons["Save"].tap()
        XCTAssertTrue(text("187/97 mmHg").waitForExistence(timeout: 15), "the reading isn't in the list")
        XCTAssertTrue(text("your care team can't see it").exists)

        app.terminate()
        app.launchArguments.removeAll { $0 == "-NVOffline" }
        app.launch()
        openVitals()
        XCTAssertTrue(text("your care team can't see it").waitForNonExistence(timeout: 30), "the reading didn't sync")
        let row = text("187/97 mmHg")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the reading is gone after syncing")
        // Rows, not labels: one row can have more than one element with its text.
        XCTAssertEqual(app.cells.containing(containing("187/97 mmHg")).count, 1,
                       "on screen: \(app.staticTexts.matching(containing("187/97")).allElementsBoundByIndex.map(\.label))")
        row.swipeLeft()  // the next tests expect Maria without a blood pressure
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
    }

    private func containing(_ part: String) -> NSPredicate { NSPredicate(format: "label CONTAINS %@", part) }
    private func text(_ part: String) -> XCUIElement { app.staticTexts.matching(containing(part)).firstMatch }

    private func openVitals() {
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30))
        openMore()
        let row = app.buttons["Vitals"].firstMatch
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.navigationBars["Vitals"].waitForExistence(timeout: 10))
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
