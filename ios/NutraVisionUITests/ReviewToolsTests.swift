import XCTest

/// Opens the monthly review, the milestones and the calorie check with the demo data.
final class ReviewToolsTests: XCTestCase {
    private let app = XCUIApplication()

    func testReviewMilestonesAndCalorieCheck() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        for _ in 0..<3 where !app.navigationBars["Progress"].exists {
            app.tabBars.firstMatch.buttons["Progress"].tap()
            _ = app.navigationBars["Progress"].waitForExistence(timeout: 5)
        }

        open("Monthly review", title: "Monthly review")
        XCTAssertTrue(app.staticTexts["Exercise"].waitForExistence(timeout: 30), "no monthly review")
        XCTAssertTrue(app.buttons["Share"].exists, "no way to share it")
        goBack(from: "Monthly review")

        open("Milestones", title: "Milestones")
        // The seed has 30 days of food.
        XCTAssertTrue(text("First week logged").waitForExistence(timeout: 30), "no milestones")
        goBack(from: "Milestones")

        open("Weight plan", title: "Weight plan")
        XCTAssertTrue(app.staticTexts["Trend weight"].waitForExistence(timeout: 30), "no weight trend")
        let check = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Check my calorie target'")).firstMatch
        for _ in 0..<5 where !(check.exists && check.isHittable) { app.swipeUp() }
        check.tap()
        XCTAssertTrue(app.navigationBars["Calorie check"].waitForExistence(timeout: 10), "the calorie check didn't open")
        // Which one depends on what other tests logged for Maria meanwhile.
        let outcomes = ["What your body seems to use", "No estimate yet", "Not offered right now"]
        let answer = app.staticTexts.matching(NSPredicate(format: "label IN %@", outcomes)).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 30), "the calorie check has no answer")
    }

    private func text(_ part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func open(_ tile: String, title: String) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", tile)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no way to open \(tile)")
        for _ in 0..<2 where !app.navigationBars[title].exists {
            button.tap()
            _ = app.navigationBars[title].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(app.navigationBars[title].exists, "\(tile) didn't open")
    }

    private func goBack(from title: String) {
        app.navigationBars[title].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 10))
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
