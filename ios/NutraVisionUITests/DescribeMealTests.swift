import XCTest

/// Types a meal, checks the foods that were found, adds butter and sees it all in the diary.
final class DescribeMealTests: XCTestCase {
    private let app = XCUIApplication()

    func testDescribeAMeal() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signInAsMaria()

        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        let describe = app.buttons["Describe a meal"].firstMatch
        for _ in 0..<3 where !describe.exists {
            app.tabBars.firstMatch.buttons["Add"].tap()
            _ = describe.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(describe.exists, "the Add menu has no way to describe a meal")
        describe.tap()

        // Not asked again if another test agreed already.
        let agree = app.buttons["Continue"]
        if agree.waitForExistence(timeout: 5) { agree.tap() }
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'What you ate or drank' AND (elementType == %d OR elementType == %d)",
                                                                         XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue)).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let find = app.buttons["Find the foods"]
        XCTAssertFalse(find.isEnabled, "an empty description can be sent")
        field.enter("Two eggs and toast")
        scroll(to: find)
        find.tap()

        XCTAssertTrue(app.staticTexts["Eggs"].waitForExistence(timeout: 30), "the eggs weren't found")
        XCTAssertTrue(app.staticTexts["Toast"].exists, "the toast wasn't found")
        let fats = app.buttons["Add oil, butter or dressing"]
        scroll(to: fats)
        fats.tap()
        app.buttons["Butter, salted"].tap()
        app.buttons["1 teaspoon"].tap()
        XCTAssertTrue(app.staticTexts["Butter, salted"].waitForExistence(timeout: 5), "the butter wasn't added")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "70-describe-meal"
        shot.lifetime = .keepAlways
        add(shot)

        let save = app.scrollViews.buttons["Add"].firstMatch  // the tab bar behind the sheet has an Add too
        for _ in 0..<4 where !(save.exists && save.isHittable) { app.swipeUp() }
        save.tap()
        XCTAssertTrue(app.navigationBars["Describe a meal"].waitForNonExistence(timeout: 20), "Add didn't close the sheet")
        sleep(2)  // the Add menu closes too
        app.tabBars.firstMatch.buttons["Diary"].tap()
        scroll(to: app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Butter, salted'")).firstMatch)
    }

    /// Lists only build the rows near the screen, so one further down doesn't exist yet.
    private func scroll(to element: XCUIElement) {
        _ = element.waitForExistence(timeout: 10)
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.exists && element.isHittable, "can't scroll to \(element)")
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
