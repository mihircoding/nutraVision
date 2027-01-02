import XCTest

/// Saves breakfast as a meal, adds it with one tap, then chooses the copy in the diary and deletes it.
final class SavedMealsTests: XCTestCase {
    private let app = XCUIApplication()

    func testSaveABreakfastAndAddItAgain() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        for _ in 0..<3 where !app.navigationBars["Diary"].exists {
            app.tabBars.firstMatch.buttons["Diary"].tap()
            _ = app.navigationBars["Diary"].waitForExistence(timeout: 5)
        }
        // One of these is Maria's breakfast every day (supabase/seed.sql); today may not have begun on the backend yet.
        let breakfast = app.buttons.matching(NSPredicate(format:
            "label CONTAINS 'Oatmeal with berries' OR label CONTAINS 'Greek yogurt with almonds' OR label CONTAINS 'Veggie omelette'"))
        if !breakfast.firstMatch.waitForExistence(timeout: 15) { app.buttons["Previous day"].tap() }
        XCTAssertTrue(breakfast.firstMatch.waitForExistence(timeout: 15), "no breakfast to save")
        let before = breakfast.count

        tap(app.buttons["Breakfast options"])
        tap(app.buttons["Save as a meal"].firstMatch)
        let editor = app.navigationBars["New meal"]
        XCTAssertTrue(editor.waitForExistence(timeout: 10), "the editor didn't open")
        snap("90-save-meal")
        editor.buttons["Save"].tap()
        XCTAssertTrue(editor.waitForNonExistence(timeout: 20), "the meal wasn't saved")

        tap(app.buttons["Add Food"].firstMatch)
        tap(app.buttons["Meals & recipes"].firstMatch)
        tap(app.buttons["Add My breakfast"].firstMatch)
        XCTAssertTrue(app.buttons["Added My breakfast"].firstMatch.waitForExistence(timeout: 20), "the meal wasn't added")
        snap("91-saved-meals")
        tap(app.navigationBars.buttons["Done"].firstMatch)
        wait(for: breakfast, toBe: before * 2)

        tap(app.buttons["Diary options"])
        tap(app.buttons["Select foods"].firstMatch)
        for i in before..<(before * 2) { breakfast.element(boundBy: i).tap() }
        snap("92-diary-select")
        tap(app.buttons["Delete"].firstMatch)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Delete '")).firstMatch
            .waitForExistence(timeout: 5), "deleting several foods didn't ask first")
        let inDialog = app.sheets.buttons["Delete"].firstMatch
        if inDialog.exists { inDialog.tap() } else { app.buttons.matching(identifier: "Delete").allElementsBoundByIndex.last?.tap() }
        wait(for: breakfast, toBe: before)
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "missing: \(element)")
        element.tap()
    }

    private func wait(for query: XCUIElementQuery, toBe count: Int) {
        let reached = expectation(for: NSPredicate(format: "count == %d", count), evaluatedWith: query)
        wait(for: [reached], timeout: 20)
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
