import XCTest

/// Opens the analysis screens behind the Progress tab with the seed.sql demo data: as the patient, and as their doctor.
final class ProgressToolsTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        app.launch()
        signOutIfNeeded()
    }

    func testPatientTools() {
        signIn("maria@nutravision.demo")
        app.tabBars.firstMatch.buttons["Progress"].tap()
        XCTAssertTrue(app.buttons["Month"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Year"].exists)
        snap("50-progress")

        open("Trends")
        XCTAssertTrue(text(containing: "Food logged on").waitForExistence(timeout: 90), "no trends")
        XCTAssertTrue(text(containing: "a day on average").waitForExistence(timeout: 5), "no average")
        snap("51-trends")
        app.swipeUp()
        sleep(1)
        snap("51b-trends-lower")
        app.swipeDown(velocity: .fast)
        app.buttons["7 days"].tap()
        XCTAssertTrue(text(containing: "of the last 7 days").waitForExistence(timeout: 90), "the period didn't change")
        snap("51c-trends-week")
        goBack(from: "Trends")

        open("Weekly report")
        // The seed covers the 30 days before setup, so last week is always full.
        app.buttons["Previous week"].tap()
        XCTAssertTrue(app.staticTexts["Daily averages"].waitForExistence(timeout: 90), "no weekly averages")
        XCTAssertTrue(app.staticTexts["Days on target"].exists)
        snap("52-weekly-report")
        app.swipeUp()
        sleep(1)
        snap("52b-weekly-report-lower")
        goBack(from: "Weekly report")

        open("Weight plan")
        XCTAssertTrue(app.staticTexts["Trend weight"].waitForExistence(timeout: 90), "no weight trend")
        XCTAssertTrue(app.staticTexts["What this means"].exists)
        snap("53-weight-plan")
        app.swipeUp()
        sleep(1)
        snap("53b-weight-plan-lower")
        goBack(from: "Weight plan")

        open("Timeline")
        XCTAssertTrue(text(containing: "Dinner").waitForExistence(timeout: 90), "no meals in the timeline")
        snap("54-timeline")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show'")).firstMatch.tap()
        let weight = app.buttons["Weight"].firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 5), "no filter for weigh-ins")
        weight.tap()
        XCTAssertTrue(text(containing: " lb").waitForExistence(timeout: 90), "no weigh-ins in the timeline")
        XCTAssertFalse(text(containing: "Dinner").exists, "the filter still shows meals")
        snap("54b-timeline-weight")
        // Twelve weekly weigh-ins are several pages: scrolling must load them all.
        let end = app.staticTexts["That's everything logged."]
        let deadline = Date().addingTimeInterval(120)
        while !end.exists && Date() < deadline { app.swipeUp() }
        XCTAssertTrue(end.exists, "older weigh-ins didn't load")
        goBack(from: "Timeline")
    }

    func testDoctorSeesTheSameTools() {
        signIn("doctor@nutravision.demo")
        let maria = app.staticTexts["Maria Lopez"].firstMatch
        XCTAssertTrue(maria.waitForExistence(timeout: 90))
        maria.tap()
        let progress = app.buttons["Progress"].firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 90))
        progress.tap()
        open("Weight plan")
        XCTAssertTrue(app.staticTexts["Trend weight"].waitForExistence(timeout: 90), "no weight trend")
        let whose = app.navigationBars.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Maria Lopez'")).firstMatch
        XCTAssertTrue(whose.exists, "the page doesn't say whose weight it is")
        snap("55-doctor-weight-plan")
    }

    // MARK: - helpers

    private func text(containing part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    private func open(_ tool: String) {
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", tool)).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 10), "no way to open \(tool)")
        dismissSavePasswordPrompt(within: 0)
        tile.tap()
        XCTAssertTrue(app.navigationBars[tool].waitForExistence(timeout: 10), "\(tool) didn't open")
    }

    private func goBack(from tool: String) {
        dismissSavePasswordPrompt(within: 0)
        app.navigationBars[tool].buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Progress"].waitForExistence(timeout: 10))
    }

    /// Relaunches before a second try, as in `ScreenTourTests`: a process whose first connection hung never recovers.
    private func signIn(_ email: String) {
        for attempt in 1...2 {
            XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 20))
            app.buttons["Sign in"].tap()
            let emailField = app.textFields["Email"]
            XCTAssertTrue(emailField.waitForExistence(timeout: 5))
            emailField.enter(email)
            app.secureTextFields["Password"].enter(DemoAccount.password)
            if RelaunchTests.submitSignIn(in: app, attempts: 1) {
                dismissSavePasswordPrompt(within: 8)
                return
            }
            if attempt == 1 {
                app.launch()
                signOutIfNeeded()
            }
        }
        XCTFail("sign-in did not reach the tab bar, even after a relaunch")
    }

    private func signOutIfNeeded() {
        let welcome = app.buttons["Create account"]
        let tabs = app.tabBars.firstMatch
        let signOut = app.buttons["Sign out"]  // with no tab bar, the slow loading screen's
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !welcome.exists && !tabs.exists && !signOut.exists { usleep(250_000) }
        if tabs.exists {
            dismissSavePasswordPrompt(within: 0)
            tabs.buttons["More"].tap()
            _ = signOut.waitForExistence(timeout: 5)
            for _ in 0..<6 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
        }
        if !welcome.exists { signOut.tap() }
        XCTAssertTrue(welcome.waitForExistence(timeout: 15), "did not reach the welcome screen")
    }

    private func dismissSavePasswordPrompt(within seconds: TimeInterval) {
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            for owner in [app, springboard] where owner.buttons["Not Now"].exists {
                owner.buttons["Not Now"].tap()
                if owner.buttons["Not Now"].waitForNonExistence(timeout: 3) { return }
            }
            usleep(250_000)
        } while Date() < deadline
    }

    private func snap(_ name: String) {
        dismissSavePasswordPrompt(within: 0)
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            try? shot.pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }
}
