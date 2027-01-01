import XCTest

/// Two demo patients in the community: James writes a post, then Maria answers, supports, reports and blocks.
/// Needs the local backend (DEMO_BACKEND=1). Names and titles are new on every run, and both leave at the end.
final class CommunityTests: XCTestCase {
    private let app = XCUIApplication()
    private let tag = String(UUID().uuidString.filter(\.isLetter).prefix(4)) + String(UUID().uuidString.prefix(4))

    func testCommunity() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
        continueAfterFailure = false
        app.launch()
        signOutIfSignedIn()
        let jamesPost = "Walking daily \(tag)"
        let mariaPost = "Soup night \(tag)"

        signIn("james@nutravision.demo")
        openCommunity(joiningAs: "Walker \(tag)", screenshots: true)
        write(title: jamesPost, text: "Ten minutes after dinner helps me.")
        snap("81-community-feed")
        backToMore()
        signOut()

        signIn("maria@nutravision.demo")
        openCommunity(joiningAs: "Cook \(tag)")
        open(jamesPost)
        let support = app.buttons["Support"].firstMatch
        XCTAssertTrue(support.waitForExistence(timeout: 60), "the post didn't open")
        tap(support)
        XCTAssertTrue(app.buttons["Support · 1"].firstMatch.waitForExistence(timeout: 60), "support isn't counted")
        let reply = element("community-reply-text")
        reply.enter("Good idea, thank you")
        tap(app.buttons["Send"].firstMatch)
        XCTAssertTrue(app.staticTexts["Good idea, thank you"].waitForExistence(timeout: 60), "the reply isn't shown")
        snap("82-community-post")

        // Report, without blocking.
        tap(app.buttons["Post options"].firstMatch)
        tap(app.buttons["Report"].firstMatch)
        tap(element("Spam or selling"))
        tap(app.navigationBars["Report"].buttons["Send"])
        XCTAssertTrue(labelled("within 24 hours").waitForExistence(timeout: 60), "the report isn't confirmed")
        tap(app.navigationBars["Report"].buttons["Close"])

        // Block: the post is gone from the feed, and comes back after unblocking.
        tap(app.buttons["Post options"].firstMatch)
        tap(app.buttons["Block Walker \(tag)"].firstMatch)
        tap(app.alerts.buttons["Block"])
        XCTAssertTrue(app.buttons["New post"].waitForExistence(timeout: 60), "blocking didn't return to the feed")
        XCTAssertTrue(labelled(jamesPost).waitForNonExistence(timeout: 60), "a blocked person's post is still in the feed")
        tap(app.buttons["Community settings"])
        snap("83-community-settings")
        let unblock = app.buttons["Unblock Walker \(tag)"]
        tap(unblock)
        XCTAssertTrue(unblock.waitForNonExistence(timeout: 60))
        back()
        XCTAssertTrue(labelled(jamesPost).waitForExistence(timeout: 60), "unblocking didn't bring the post back")

        // A post that sounds like a crisis offers help first. It isn't sent here.
        tap(app.buttons["New post"])
        fill(title: "Hard week", text: "I want to die")
        tap(app.navigationBars["New post"].buttons["Post"])
        XCTAssertTrue(labelled("You don't have to go through this alone").waitForExistence(timeout: 10), "no help is offered")
        snap("84-community-help")
        tap(scrollTo(app.buttons["Keep editing"].firstMatch))
        tap(app.navigationBars["New post"].buttons["Cancel"])

        // Write one and delete it again.
        write(title: mariaPost, text: "Lentils and carrots tonight.")
        open(mariaPost)
        XCTAssertTrue(app.staticTexts["Lentils and carrots tonight."].waitForExistence(timeout: 60))
        tap(app.buttons["Post options"].firstMatch)
        tap(app.buttons["Delete"].firstMatch)
        tap(app.alerts.buttons["Delete"])
        XCTAssertTrue(app.buttons["New post"].waitForExistence(timeout: 60), "deleting didn't return to the feed")
        XCTAssertTrue(labelled(mariaPost).waitForNonExistence(timeout: 60), "the deleted post is still in the feed")

        leave()
        backToMore()
        signOut()
        signIn("james@nutravision.demo")
        openCommunity(joiningAs: "Walker \(tag)")
        leave()
    }

    // MARK: - the community

    /// Joins first, unless this account already did.
    private func openCommunity(joiningAs name: String, screenshots: Bool = false) {
        // A tap while iOS's "Save Password?" sheet is still closing gets lost.
        for _ in 0..<3 where !app.navigationBars["More"].exists {
            app.tabBars.firstMatch.buttons["More"].tap()
            _ = app.navigationBars["More"].waitForExistence(timeout: 5)
        }
        tap(scrollTo(app.buttons["Community"].firstMatch))
        let field = app.textFields["Display name"]
        let newPost = app.buttons["New post"]
        let guidelines = labelled("Be kind")
        let deadline = Date().addingTimeInterval(90)
        while Date() < deadline && !guidelines.exists && !newPost.exists { usleep(250_000) }
        if newPost.exists { return }
        if screenshots { snap("80-community-join") }
        scrollTo(field).enter(name)
        let done = app.toolbars.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        let agree = scrollTo(app.switches["I agree to the guidelines"].firstMatch)
        // The switch is at the right end of the row; a tap on its middle does nothing.
        for _ in 0..<3 where (agree.value as? String) != "1" {
            agree.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            usleep(500_000)
        }
        tap(scrollTo(app.buttons["Join the community"].firstMatch))
        XCTAssertTrue(newPost.waitForExistence(timeout: 90), "joining didn't open the feed")
    }

    private func write(title: String, text: String) {
        tap(app.buttons["New post"])
        fill(title: title, text: text)
        tap(app.navigationBars["New post"].buttons["Post"])
        XCTAssertTrue(app.navigationBars["New post"].waitForNonExistence(timeout: 60), "the post wasn't sent")
        XCTAssertTrue(labelled(title).waitForExistence(timeout: 60), "the new post isn't in the feed")
    }

    private func fill(title: String, text: String) {
        let titleField = app.textFields["Title"]
        XCTAssertTrue(titleField.waitForExistence(timeout: 10))
        titleField.enter(title)
        element("community-post-text").enter(text)
    }

    private func open(_ title: String) {
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        tap(scrollTo(row))
    }

    private func leave() {
        tap(app.buttons["Community settings"])
        tap(scrollTo(app.buttons["Leave the community"].firstMatch))
        tap(app.alerts.buttons["Leave"])
        XCTAssertTrue(labelled("Be kind").waitForExistence(timeout: 60))
        XCTAssertTrue(app.navigationBars["Community"].waitForExistence(timeout: 60), "leaving didn't return to the join screen")
    }

    // MARK: - helpers

    /// By identifier or label, whatever kind of element it is: a text field that grows is a text view to XCTest.
    private func element(_ name: String) -> XCUIElement { app.descendants(matching: .any)[name].firstMatch }

    private func labelled(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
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

    @discardableResult
    private func scrollTo(_ element: XCUIElement) -> XCUIElement {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            dismissSavePassword(within: 0)
            app.swipeUp()
        }
        return element
    }

    private func back() { tap(app.navigationBars.buttons.element(boundBy: 0)) }

    private func backToMore() {
        back()
        XCTAssertTrue(app.navigationBars["More"].waitForExistence(timeout: 10))
    }

    private func signIn(_ email: String) {
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 20))
        app.buttons["Sign in"].tap()
        let emailField = app.textFields["Email"]
        XCTAssertTrue(emailField.waitForExistence(timeout: 5))
        emailField.enter(email)
        app.secureTextFields["Password"].enter(DemoAccount.password)
        XCTAssertTrue(RelaunchTests.submitSignIn(in: app), "sign-in did not reach the tab bar, even after a retry")
        dismissSavePassword(within: 8)
    }

    private func signOut() {
        tap(scrollTo(app.buttons["Sign out"].firstMatch))
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 30), "sign-out did not return to the welcome screen")
    }

    /// The session survives relaunches, so another test may have left the app signed in.
    private func signOutIfSignedIn() {
        let welcome = app.buttons["Create account"]
        let tabs = app.tabBars.firstMatch
        let loadingSignOut = app.buttons["Sign out"]
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !welcome.exists && !tabs.exists && !loadingSignOut.exists { usleep(250_000) }
        if tabs.exists {
            tabs.buttons["More"].tap()
            signOut()
        } else if loadingSignOut.exists {
            loadingSignOut.tap()
        }
        XCTAssertTrue(welcome.waitForExistence(timeout: 15))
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
        dismissSavePassword(within: 0)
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
