import XCTest

/// Pastes a recipe, fills in the one amount it doesn't give, saves it and finds it under My recipes.
final class RecipeImportTests: XCTestCase {
    private let app = XCUIApplication()

    func testPasteCheckAndSave() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        let name = "Oat bowl \(UUID().uuidString.prefix(4))"
        app.launch()
        signInAsMaria()

        for _ in 0..<3 where !app.navigationBars["Diary"].exists {
            app.tabBars.firstMatch.buttons["Diary"].tap()
            _ = app.navigationBars["Diary"].waitForExistence(timeout: 5)
        }
        tap(app.buttons["Add Food"].firstMatch)
        tap(app.buttons["Meals & recipes"].firstMatch)
        tap(app.buttons["Import a recipe"].firstMatch)
        tap(app.buttons["Text"].firstMatch)
        let text = app.textViews["recipe-import-text"]
        XCTAssertTrue(text.waitForExistence(timeout: 10), "no place to paste")
        // The app knows these foods itself, so this doesn't depend on the search.
        text.enter("\(name)\nServes 2\n1 cup rolled oats\n2 bananas\nSalt to taste")
        let done = app.toolbars.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        tap(app.buttons["Read ingredients"].firstMatch)

        XCTAssertTrue(labelled("2 of 3 ingredients counted").waitForExistence(timeout: 20), "the lines weren't read")
        XCTAssertTrue(labelled("amount not known").exists, "salt without an amount isn't marked")
        snap("95-recipe-import")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Salt to taste'")).firstMatch)
        let grams = app.textFields["recipe-import-grams"]
        XCTAssertTrue(grams.waitForExistence(timeout: 10))
        grams.enter("2")
        snap("96-recipe-import-line")
        tap(app.navigationBars["Ingredient"].buttons.element(boundBy: 0))
        XCTAssertTrue(labelled("3 of 3 ingredients counted").waitForExistence(timeout: 10), "the typed amount doesn't count")
        tap(app.navigationBars["Import a recipe"].buttons["Save"])
        XCTAssertTrue(app.buttons["Add \(name)"].waitForExistence(timeout: 30), "the recipe isn't under My recipes")
    }

    // MARK: - helpers

    private func labelled(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    /// Waits until it can be tapped. iOS's "Save Password?" sheet can come up long after the sign-in and cover it.
    private func tap(_ element: XCUIElement) {
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline && !(element.exists && element.isHittable) {
            dismissSavePassword(within: 0)
            usleep(250_000)
        }
        XCTAssertTrue(element.exists, "missing \(element)")
        element.tap()
    }

    private func signInAsMaria() {
        let tabs = app.tabBars.firstMatch
        let welcome = app.buttons["Create account"]
        let signOut = app.buttons["Sign out"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !tabs.exists && !welcome.exists && !signOut.exists { usleep(250_000) }
        if tabs.exists && tabs.buttons["Dashboard"].exists { return }  // a patient from another test
        if tabs.exists {
            tabs.buttons["More"].tap()
            for _ in 0..<8 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
        }
        if !welcome.exists { signOut.tap() }
        XCTAssertTrue(welcome.waitForExistence(timeout: 30))
        app.buttons["Sign in"].tap()
        let email = app.textFields["Email"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        email.enter("maria@nutravision.demo")  // supabase/seed.sql
        app.secureTextFields["Password"].enter(DemoAccount.password)
        XCTAssertTrue(RelaunchTests.submitSignIn(in: app), "sign-in did not reach the tab bar, even after a retry")
        dismissSavePassword(within: 8)
    }

    private func dismissSavePassword(within seconds: TimeInterval) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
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
