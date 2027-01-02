import XCTest

/// Adds a recipe to the plan, finds it in the planner and the grocery list, logs it, and previews "Plan my week".
final class MealPlannerTests: XCTestCase {
    private let app = XCUIApplication()

    func testPlanShopAndEat() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        for _ in 0..<3 where !app.navigationBars["More"].exists {
            app.tabBars.firstMatch.buttons["More"].tap()
            _ = app.navigationBars["More"].waitForExistence(timeout: 5)
        }
        tap(app.buttons["Recipes"].firstMatch, until: app.navigationBars["Recipes"])
        tap(labelled("g protein"), until: app.navigationBars["Recipe"])
        let form = app.navigationBars["Add to plan"]
        tap(app.navigationBars["Recipe"].buttons["Add to plan"], until: form)
        // The recipe behind the sheet has an "Add to plan" in its bar; the form's is in a cell.
        let add = app.cells.buttons["Add to plan"].firstMatch
        XCTAssertTrue(scroll(to: add), "no Add to plan button")
        add.tap()
        XCTAssertTrue(form.waitForNonExistence(timeout: 30), "the recipe wasn't added to the plan")
        app.navigationBars["Recipe"].buttons.firstMatch.tap()

        tap(app.navigationBars["Recipes"].buttons["Meal planner"], until: app.navigationBars["Meal planner"])
        XCTAssertTrue(app.buttons["Grocery list"].waitForExistence(timeout: 30), "the plan didn't load")
        tap(app.buttons["Grocery list"], until: app.navigationBars["Grocery list"])
        XCTAssertTrue(labelled("Recipes use").waitForExistence(timeout: 10), "no ingredients in the grocery list")
        snap("91-grocery-list")
        app.navigationBars["Grocery list"].buttons.firstMatch.tap()

        let eat = labelled("I ate this")
        XCTAssertTrue(scroll(to: eat), "the recipe isn't in today's plan")
        snap("90-meal-planner")
        eat.tap()
        let logged = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'In your diary'")).firstMatch
        XCTAssertTrue(logged.waitForExistence(timeout: 30), "the meal wasn't logged")

        // Next week, so that there are seven days to fill. Nothing is saved.
        let next = app.buttons["Next week"]
        for _ in 0..<6 where !(next.exists && next.isHittable) { app.swipeDown() }
        next.tap()
        tap(app.buttons["Plan my week"], until: app.navigationBars["Plan my week"])
        let nothing = app.buttons["I have nothing to avoid"]
        if nothing.waitForExistence(timeout: 3) { nothing.tap() }
        let make = app.buttons["Make a plan"]
        XCTAssertTrue(scroll(to: make))
        make.tap()
        XCTAssertTrue(app.buttons["Use this plan"].waitForExistence(timeout: 20), "no plan was made")
        snap("92-plan-my-week")
    }

    // MARK: - helpers

    private func labelled(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func tap(_ element: XCUIElement, until next: XCUIElement) {
        let deadline = Date().addingTimeInterval(40)
        repeat {
            dismissSavePassword()
            if next.exists { return }
            if element.exists && element.isHittable { element.tap() } else { app.swipeUp() }
            if next.waitForExistence(timeout: 4) { return }
        } while Date() < deadline
        XCTFail("tapping \(element) never showed \(next)")
    }

    private func scroll(to element: XCUIElement) -> Bool {
        for _ in 0..<12 {
            if element.waitForExistence(timeout: 1) && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    private func dismissSavePassword() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for owner in [app, springboard] where owner.buttons["Not Now"].exists { owner.buttons["Not Now"].tap() }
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
