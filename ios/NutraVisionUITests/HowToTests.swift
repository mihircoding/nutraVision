import XCTest

/// Opens More > "How to use the app", plays the video and jumps to a chapter.
final class HowToTests: XCTestCase {
    private let app = XCUIApplication()

    func testVideoAndChapters() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        for _ in 0..<3 where !app.navigationBars["More"].exists {
            app.tabBars.firstMatch.buttons["More"].tap()
            _ = app.navigationBars["More"].waitForExistence(timeout: 5)
        }
        let row = app.buttons["How to use the app"].firstMatch
        XCTAssertTrue(app.navigationBars["More"].exists, "More didn't open")
        for _ in 0..<4 where !(row.exists && row.isHittable) { app.swipeUp() }
        row.tap()

        let play = app.buttons["Play the video"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), "the how-to screen didn't open")
        play.tap()
        XCTAssertTrue(play.waitForNonExistence(timeout: 15), "the video didn't start")

        // The next chapter lights up by itself only if the video really plays on from the one tapped.
        let health = app.buttons["Connect Apple Health"].firstMatch
        for _ in 0..<8 where !(health.exists && health.isHittable) { app.swipeUp(velocity: .slow) }
        health.tap()
        let next = app.buttons["Share with your doctor"].firstMatch
        let selected = expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: next)
        wait(for: [selected], timeout: 60)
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
