import XCTest

/// Scans a menu from the photo library, as `ScreenTourTests.testChoosePhoto` does for food: the simulator has no camera,
/// and the local backend (supabase/local/server.mjs) answers any photo with its test menu.
final class MenuScanTests: XCTestCase {
    private let app = XCUIApplication()

    func testScanMenuAndAddADish() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()
        openMenuScan()

        let agree = app.buttons["Continue"]
        XCTAssertTrue(agree.waitForExistence(timeout: 5), "photos could go to the AI without asking")
        XCTAssertFalse(app.buttons["Choose a photo"].exists, "a photo can be chosen before agreeing")
        snap("60-menu-consent")
        agree.tap()
        let choose = app.buttons["Choose a photo"].firstMatch
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30), "the photo picker shows no photos")
        sleep(2)
        // By position: iOS runs the picker in its own process, and its photos report as not hittable.
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()

        let restaurant = app.staticTexts["Test Kitchen"]
        XCTAssertTrue(restaurant.waitForExistence(timeout: 90), "the menu wasn't read")
        XCTAssertTrue(text(containing: "Always tell the staff").exists, "no allergy warning above the dishes")
        XCTAssertTrue(text(containing: "longer than one scan").exists, "doesn't say that dishes are missing")
        snap("61-menu-results")

        let dish = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Grilled chicken salad'")).firstMatch
        scroll(to: dish)
        dish.tap()
        XCTAssertTrue(app.navigationBars["Dish"].waitForExistence(timeout: 5))
        snap("62-menu-dish")
        let add = app.buttons["Add to diary"]
        scroll(to: add)
        snap("63-menu-dish-lower")
        add.tap()
        XCTAssertTrue(app.navigationBars["Dish"].waitForNonExistence(timeout: 20), "Add didn't close the dish")
        sleep(2)  // the Add menu closes too
        app.tabBars.firstMatch.buttons["Diary"].tap()
        let logged = text(containing: "Grilled chicken salad")
        scroll(to: logged)
        snap("64-diary-with-menu-dish")
    }

    // MARK: - helpers

    private func text(containing part: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// Lists only build the rows near the screen, so one further down doesn't exist yet.
    private func scroll(to element: XCUIElement) {
        _ = element.waitForExistence(timeout: 10)
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.exists && element.isHittable, "can't scroll to \(element)")
    }

    /// Signs out first, so that the AI consent is asked again.
    private func signInAsMaria() {
        let welcome = app.buttons["Create account"]
        let tabBar = app.tabBars.firstMatch
        let signOut = app.buttons["Sign out"]  // the loading and onboarding screens have one too
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !welcome.exists && !tabBar.exists && !signOut.exists { usleep(250_000) }
        if tabBar.exists {
            tabBar.buttons["More"].tap()
            _ = signOut.waitForExistence(timeout: 5)
            for _ in 0..<6 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
        }
        if !welcome.exists { signOut.tap() }
        XCTAssertTrue(welcome.waitForExistence(timeout: 15), "no welcome screen to sign in from")

        // A new process for the second try: see ScreenTourTests.signIn.
        for attempt in 1...2 {
            XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 20))
            app.buttons["Sign in"].tap()
            let email = app.textFields["Email"]
            XCTAssertTrue(email.waitForExistence(timeout: 5))
            email.enter("maria@nutravision.demo")  // supabase/seed.sql
            app.secureTextFields["Password"].enter(DemoAccount.password)
            if RelaunchTests.submitSignIn(in: app, attempts: 1) { return }
            if attempt == 1 { app.launch() }
        }
        XCTFail("sign-in did not reach the tab bar, even after a relaunch")
    }

    /// Opens the Add menu and taps Menu scan. The "Save Password?" sheet can come up over either long after the sign-in.
    private func openMenuScan() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let row = app.buttons["Menu scan"].firstMatch
        let add = app.tabBars.firstMatch.buttons["Add"]
        let deadline = Date().addingTimeInterval(30)
        repeat {
            for owner in [app, springboard] where owner.buttons["Not Now"].exists { owner.buttons["Not Now"].tap() }
            if row.exists && row.isHittable { row.tap(); return }
            if !row.exists && add.exists && add.isHittable { add.tap() }
            usleep(500_000)
        } while Date() < deadline
        XCTFail("no Menu scan in the Add menu")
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
