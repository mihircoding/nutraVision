import XCTest

/// Opens More > Recipes, filters by diet and meal, opens a recipe and adds it to the diary.
final class RecipesTests: XCTestCase {
    private let app = XCUIApplication()

    func testFindARecipeAndAddItToTheDiary() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInIfNeeded()

        let more = app.tabBars.firstMatch.buttons["More"]
        let recipes = app.buttons["Recipes"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 20))
        tap(more, until: app.navigationBars["More"])
        XCTAssertTrue(scroll(to: recipes), "no Recipes row in More")
        tap(recipes, until: app.navigationBars["Recipes"])
        snap("50-recipes-for-you")

        let diet = app.buttons.matching(NSPredicate(format: "identifier == 'recipe-diet' OR label == 'Diet'")).firstMatch
        let vegan = app.buttons["Vegan"].firstMatch
        tap(diet, until: vegan)
        vegan.tap()
        XCTAssertTrue(vegan.waitForNonExistence(timeout: 5) || diet.isHittable, "the diet menu stayed open")
        app.segmentedControls.buttons["Lunch"].firstMatch.tap()

        // Without the diet filter the tuna salad comes just before the soup.
        let soup = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Red lentil and carrot soup'")).firstMatch
        XCTAssertTrue(soup.waitForExistence(timeout: 10), "the vegan lunches don't show the lentil soup")
        let tuna = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Tuna, white bean'")).firstMatch
        XCTAssertFalse(tuna.exists, "a fish recipe under Vegan")
        snap("51-recipes-vegan-lunch")
        tap(soup, until: app.navigationBars["Recipe"])
        let lentils = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Red lentils, dry'")).firstMatch
        XCTAssertTrue(scroll(to: lentils), "no ingredients")
        snap("52-recipe-detail")

        // The header reads "Add to diary" too, but only the button is a button.
        let add = app.buttons["Add to diary"].firstMatch
        XCTAssertTrue(scroll(to: add), "no Add to diary button")
        add.tap()
        let added = app.staticTexts["Added to today's lunch"].firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 75), "the recipe wasn't added")
        snap("53-recipe-added")

        app.tabBars.firstMatch.buttons["Diary"].tap()
        let logged = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'Red lentil and carrot soup'")).firstMatch
        XCTAssertTrue(logged.waitForExistence(timeout: 20) || scroll(to: logged), "the recipe isn't in the diary")
        snap("54-recipe-in-diary")
    }

    // MARK: - helpers

    /// The session survives relaunches, so an earlier test may have left any account signed in, or none.
    /// A doctor has no recipes: sign out of that one first.
    private func signInIfNeeded() {
        let tabBar = app.tabBars.firstMatch
        let welcome = app.buttons["Create account"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !tabBar.exists && !welcome.exists { usleep(250_000) }
        if tabBar.exists {
            if tabBar.buttons["Diary"].exists { return }
            tabBar.buttons["More"].tap()
            let signOut = app.buttons["Sign out"]
            XCTAssertTrue(scroll(to: signOut), "no Sign out button")
            signOut.tap()
        } else if !welcome.exists && app.buttons["Sign out"].exists {
            app.buttons["Sign out"].tap()  // onboarding or the loading screen
        }
        XCTAssertTrue(welcome.waitForExistence(timeout: 20), "did not reach the welcome screen")
        for attempt in 1...2 {
            app.buttons["Sign in"].firstMatch.tap()
            let email = app.textFields["Email"]
            XCTAssertTrue(email.waitForExistence(timeout: 5))
            email.enter("maria@nutravision.demo")  // supabase/seed.sql
            app.secureTextFields["Password"].enter(DemoAccount.password)
            if RelaunchTests.submitSignIn(in: app, attempts: 1) {
                dismissSavePasswordPrompt(within: 8)
                return
            }
            // A new process connects at once when the first one's TLS handshake hung; see ScreenTourTests.
            if attempt == 1 {
                app.launch()
                if tabBar.waitForExistence(timeout: 10) { return }
            }
        }
        XCTFail("sign-in did not reach the tab bar, even after a relaunch")
    }

    /// Taps until `next` shows. The "Save Password?" sheet can come up at any moment and swallow a tap.
    private func tap(_ element: XCUIElement, until next: XCUIElement) {
        let deadline = Date().addingTimeInterval(40)
        repeat {
            dismissSavePasswordPrompt(within: 0)
            if next.exists { return }
            if element.exists && element.isHittable { element.tap() } else { app.swipeUp() }
            if next.waitForExistence(timeout: 4) { return }
        } while Date() < deadline
        XCTFail("tapping \(element) never showed \(next)")
    }

    private func scroll(to element: XCUIElement) -> Bool {
        for _ in 0..<12 {
            dismissSavePasswordPrompt(within: 0)
            if element.exists && element.isHittable { return true }
            app.swipeUp()
        }
        return element.exists && element.isHittable
    }

    private func dismissSavePasswordPrompt(within seconds: TimeInterval) {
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
