import XCTest

/// Walks the app's main screens and saves a PNG of each to $SCREENSHOT_DIR
/// (CI sets it; when unset, screenshots are only attached to the test result).
/// The signed-in tours use the seed.sql demo accounts and run only when CI sets
/// DEMO_BACKEND=1, i.e. when the app was built against a seeded Supabase project.
final class ScreenTourTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launch()
        signOutIfNeeded()
    }

    func testSignedOutScreens() {
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 20))
        snap("10-welcome")

        app.buttons["Create account"].tap()
        XCTAssertTrue(app.navigationBars["Create account"].waitForExistence(timeout: 5))
        snap("11-sign-up-patient")

        app.buttons["Doctor"].tap()
        XCTAssertTrue(app.staticTexts["CREDENTIALS"].waitForExistence(timeout: 5)
                      || app.staticTexts["Credentials"].exists)
        snap("12-sign-up-doctor")

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 5))
        app.buttons["Sign in"].tap()
        sleep(1)
        snap("13-sign-in")
    }

    func testPatientScreens() throws {
        try requireBackend()
        signIn("maria@nutravision.demo")
        let tabs = app.tabBars.firstMatch

        XCTAssertTrue(app.navigationBars["Dashboard"].waitForExistence(timeout: 20))
        sleep(4)
        snap("20-patient-dashboard")
        app.swipeUp()
        sleep(1)
        snap("21-patient-dashboard-lower")

        tabs.buttons["Diary"].tap()
        sleep(3)
        snap("22-patient-diary")
        // Seed data covers the 30 days before setup, so show yesterday's full diary too.
        if app.buttons["Previous day"].exists {
            app.buttons["Previous day"].tap()
            sleep(3)
            snap("22b-patient-diary-yesterday")
        }

        tabs.buttons["Progress"].tap()
        sleep(4)
        snap("23-patient-progress")

        tabs.buttons["Add"].tap()
        XCTAssertTrue(app.buttons["Search food"].waitForExistence(timeout: 5))
        snap("24-patient-add-sheet")
        checkAddFoodCancel()

        app.buttons["Search food"].tap()
        let search = app.searchFields.firstMatch
        if search.waitForExistence(timeout: 5) {
            search.enter("oatmeal\n")
            sleep(6)
            snap("25-patient-food-search")
        }
        swipeAwaySheets()

        tabs.buttons["More"].tap()
        sleep(2)
        snap("26-patient-more")
        if app.buttons["Care Team"].exists || app.staticTexts["Care Team"].exists {
            app.staticTexts["Care Team"].firstMatch.tap()
            sleep(3)
            snap("27-patient-care-team")
            let viewed = app.buttons["Who viewed my records"].firstMatch
            XCTAssertTrue(viewed.waitForExistence(timeout: 5), "patients can't see who viewed their records")
            viewed.tap()
            sleep(3)
            snap("27b-patient-who-viewed")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.navigationBars["Care Team"].waitForExistence(timeout: 5))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        do {
            openFromMore("Vitals")
            sleep(3)
            snap("28-patient-vitals")
            let log = app.navigationBars["Vitals"].buttons["Log a reading"]
            if log.waitForExistence(timeout: 3) { log.tap() }
            if app.buttons["Blood pressure"].waitForExistence(timeout: 3) {
                app.buttons["Blood pressure"].tap()
                sleep(1)
                let systolic = app.textFields["Systolic in millimeters of mercury"]
                if systolic.waitForExistence(timeout: 3) {
                    systolic.enter("185")
                    app.textFields["Diastolic in millimeters of mercury"].tap()
                    app.textFields["Diastolic in millimeters of mercury"].typeText("112")
                    let done = app.toolbars.buttons["Done"].firstMatch
                    if done.exists { done.tap() }  // the advice sits under the keyboard
                    sleep(1)
                    snap("29-patient-log-blood-pressure")  // crisis advice; cancelled, never saved
                }
                // 6.1 is an ordinary reading in mmol/L and an impossible one in mg/dL: the form must ask.
                app.buttons["Blood sugar"].firstMatch.tap()
                let sugar = app.textFields["Blood sugar in mg/dL"]
                if sugar.waitForExistence(timeout: 3) {
                    sugar.enter("6.1")
                    let question = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Does your meter show mmol/L")).firstMatch
                    XCTAssertTrue(question.waitForExistence(timeout: 5), "a mmol/L number typed as mg/dL isn't questioned")
                    snap("29b-patient-log-glucose-unit")
                    sugar.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3) + "62")
                    let done = app.toolbars.buttons["Done"].firstMatch
                    if done.exists { done.tap() }  // the advice sits under the keyboard
                    XCTAssertTrue(app.buttons["Remind me in 15 minutes"].waitForExistence(timeout: 5), "no recheck reminder for a low")
                    snap("29c-patient-log-low-glucose")
                }
                app.buttons["Cancel"].tap()
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        // The symptom diary, and the advice for a red-flag symptom (cancelled, never saved).
        do {
            openFromMore("Symptoms")
            sleep(3)
            snap("28b-patient-symptoms")
            let log = app.navigationBars["Symptoms"].buttons["Log symptoms"]
            if log.waitForExistence(timeout: 3) {
                log.tap()
                let stuck = app.buttons["Food stuck in throat or chest"]
                if stuck.waitForExistence(timeout: 3) {
                    app.buttons["Bloating"].tap()
                    stuck.tap()
                    for _ in 0..<3 where !app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "emergency room")).firstMatch.isHittable {
                        app.swipeUp()
                    }
                    sleep(1)
                    snap("28c-patient-log-symptoms")
                }
                app.buttons["Cancel"].tap()
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        // The page to take to an appointment.
        openFromMore("Visit summary")
        // Maria's blood sugar line: near the top, since a list only loads the rows on screen.
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "% from 70 ")).firstMatch
            .waitForExistence(timeout: 90), "the visit summary is empty")  // as sign-up: CI's requests can stall
        snap("28d-patient-visit-summary")
        app.navigationBars["Visit summary"].buttons["Share as PDF"].tap()
        sleep(3)
        snap("28e-patient-visit-summary-share")
        let closeShare = app.buttons["Close"].firstMatch
        if closeShare.waitForExistence(timeout: 5) { closeShare.tap() } else { app.swipeDown(velocity: .fast) }
        XCTAssertTrue(app.navigationBars["Visit summary"].buttons.element(boundBy: 0).waitForExistence(timeout: 5))
        sleep(1)
        app.navigationBars["Visit summary"].buttons.element(boundBy: 0).tap()
        // A digestive condition, with its recipe ideas.
        do {
            openFromMore("Conditions")
            let ibd = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "IBD")).firstMatch
            if !ibd.waitForExistence(timeout: 3) { app.swipeUp() }
            if ibd.exists {
                ibd.tap()
                sleep(1)
                // Scroll until the first recipe is on screen, then a little more to show the list.
                // The row is one combined link element, so match on its label.
                let firstRecipe = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "label BEGINSWITH %@", "Chicken Meatballs")).firstMatch
                for _ in 0..<6 where !(firstRecipe.exists && firstRecipe.isHittable) { app.swipeUp() }
                app.swipeUp()
                sleep(1)
                snap("29b-condition-recipes")
            }
        }
    }

    /// The app's main job: finds a food, adds it to today's breakfast, sees it in the diary, then deletes it.
    func testLogFood() throws {
        try requireBackend()
        signIn("maria@nutravision.demo")
        app.tabBars.firstMatch.buttons["Diary"].tap()
        let addFood = app.buttons["Add Food"].firstMatch  // Breakfast's
        XCTAssertTrue(addFood.waitForExistence(timeout: 10))
        let banana = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Bananas, raw'")).firstMatch
        XCTAssertFalse(banana.exists, "the diary already has a banana")
        addFood.tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.enter("banana\n")
        XCTAssertTrue(banana.waitForExistence(timeout: 15), "the search didn't find a banana")
        banana.tap()
        XCTAssertTrue(app.navigationBars["Food"].waitForExistence(timeout: 5))
        snap("43-food-detail")
        // The form's button; a plain "Add" also matches the tab behind the sheet.
        let add = app.collectionViews.buttons["Add"].firstMatch
        for _ in 0..<3 where !(add.exists && add.isHittable) { app.swipeUp() }
        add.tap()
        XCTAssertTrue(app.navigationBars["Food"].waitForNonExistence(timeout: 15), "Add didn't close the food")
        XCTAssertTrue(app.navigationBars["Diary"].waitForExistence(timeout: 5))
        XCTAssertTrue(banana.waitForExistence(timeout: 10), "the banana isn't in the diary")
        snap("44-diary-with-banana")
        banana.swipeLeft()
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        delete.tap()
        XCTAssertTrue(banana.waitForNonExistence(timeout: 15), "the deleted banana is still in the diary")
    }

    /// A barcode typed by hand finds the product (the simulator has no camera). Nothing is saved.
    func testTypedBarcode() throws {
        try requireBackend()
        signIn("maria@nutravision.demo")
        chooseFromAddMenu("Barcode")
        let number = app.textFields["Barcode number"]
        XCTAssertTrue(number.waitForExistence(timeout: 5), "there's nowhere to type the barcode")
        let lookUp = app.buttons["Look up"]
        number.enter("12345")
        XCTAssertFalse(lookUp.isEnabled, "looks up an incomplete barcode")
        number.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue
                        + XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + "012345678905")
        snap("45-type-barcode")
        lookUp.tap()
        XCTAssertTrue(app.navigationBars["Food"].waitForExistence(timeout: 15), "the product didn't open")
        XCTAssertTrue(app.staticTexts["Instant Oatmeal"].exists, "opened another product")
        snap("46-barcode-product")
    }

    /// A photo chosen from the library is analyzed like one from the camera. Nothing is saved.
    func testChoosePhoto() throws {
        try requireBackend()
        signIn("maria@nutravision.demo")
        chooseFromAddMenu("Photo scan")
        let agree = app.buttons["Continue"]
        XCTAssertTrue(agree.waitForExistence(timeout: 5), "photos could go to the AI without asking")
        XCTAssertFalse(app.buttons["Choose a photo"].exists, "a photo can be chosen before agreeing")
        agree.tap()
        let choose = app.buttons["Choose a photo"].firstMatch
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        // The simulator comes with a few sample photos.
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30), "the photo picker shows no photos")
        sleep(2)
        snap("47a-photo-picker")
        // By position: iOS runs the picker in its own process, and its photos report as not hittable.
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["Oatmeal"].waitForExistence(timeout: 90), "the photo wasn't analyzed")
        snap("47-photo-result")
    }

    /// Logs a weight in pounds (the simulator's region is the US), sees it in pounds, then deletes it.
    func testWeightInPounds() throws {
        try requireBackend()
        signIn("maria@nutravision.demo")
        app.tabBars.firstMatch.buttons["More"].tap()
        let profile = app.buttons["Profile & Goals"].firstMatch
        XCTAssertTrue(profile.waitForExistence(timeout: 10))
        profile.tap()
        XCTAssertTrue(app.textFields["Height, feet"].waitForExistence(timeout: 5), "height isn't in feet and inches")
        XCTAssertTrue(app.textFields["Weight in pounds"].exists, "weight isn't in pounds")
        snap("40-profile-goals")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        openFromMore("Weight history")
        let logWeight = app.navigationBars["Weight"].buttons["Log weight"]
        XCTAssertTrue(logWeight.waitForExistence(timeout: 5))
        logWeight.tap()
        let field = app.textFields["Weight"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let current = field.value as? String ?? ""
        XCTAssertGreaterThan(Double(current) ?? 0, 0, "the current weight isn't filled in: \(current)")
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()  // cursor after the last digit
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + "185")
        snap("41-log-weight")
        app.navigationBars["Log weight"].buttons["Save"].tap()

        let row = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "185.0 lb")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "the logged weight isn't listed as 185.0 lb")
        snap("42-weight-history")
        row.swipeLeft()
        let delete = app.buttons["Delete"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 3))
        delete.tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 15), "the deleted weight is still listed")
    }

    func testDoctorScreens() throws {
        try requireBackend()
        signIn("doctor@nutravision.demo")
        let tabs = app.tabBars.firstMatch

        XCTAssertTrue(app.navigationBars["Patients"].waitForExistence(timeout: 20))
        sleep(4)
        snap("30-doctor-patients")

        let maria = app.staticTexts["Maria Lopez"].firstMatch
        if maria.waitForExistence(timeout: 5) {
            maria.tap()
            sleep(4)
            checkShown("Greek yogurt with almonds", orNever: "No exercise logged")  // she logged yoga too
            let whose = app.navigationBars.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS 'Maria Lopez' AND label CONTAINS 'Born'")).firstMatch
            XCTAssertTrue(whose.exists, "the patient's page doesn't say whose it is")
            snap("31-doctor-patient-detail")
            app.swipeUp()
            sleep(1)
            snap("32-doctor-patient-detail-lower")
            app.buttons["Body"].tap()
            sleep(4)
            checkShown("mg/dL", orNever: "No weigh-ins in the last 90 days")
            snap("34-doctor-patient-vitals")
            app.buttons["Notes"].tap()
            sleep(2)
            snap("35-doctor-patient-notes")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        let james = app.staticTexts["James Carter"].firstMatch
        if james.waitForExistence(timeout: 5) {
            james.tap()
            sleep(3)
            app.buttons["Body"].tap()
            sleep(4)
            checkShown("mmHg", orNever: "No weigh-ins in the last 90 days")
            snap("36-doctor-patient-blood-pressure")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
        // Alex has IBS: his symptom diary and the food it points to.
        let alex = app.staticTexts["Alex Kim"].firstMatch
        if alex.waitForExistence(timeout: 5) {
            alex.tap()
            sleep(3)
            app.buttons["Body"].tap()
            sleep(4)
            let header = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Symptoms, last 30 days")).firstMatch
            for _ in 0..<4 where !(header.exists && header.isHittable) { app.swipeUp() }
            sleep(1)
            snap("37-doctor-patient-symptoms")
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        tabs.buttons["Requests"].tap()
        sleep(2)
        snap("33-doctor-requests")
    }

    // MARK: - helpers

    /// Waits for the patient's data. CI's simulator can stall a request, so slow data is only logged, but the page
    /// must never state that there is none (`empty`) while it hasn't arrived: a doctor would take that as a fact.
    private func checkShown(_ data: String, orNever empty: String) {
        let shown = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", data)).firstMatch
        let deadline = Date().addingTimeInterval(75)
        while !shown.exists && Date() < deadline {
            XCTAssertFalse(app.staticTexts[empty].exists && !shown.exists, "says \"\(empty)\" before the data arrived")
            usleep(500_000)
        }
        if !shown.exists { print("SLOW-DEBUG \"\(data)\" not shown after 75s") }
    }

    private func requireBackend() throws {
        guard ProcessInfo.processInfo.environment["DEMO_BACKEND"] == "1" else {
            throw XCTSkip("No seeded backend configured (DEMO_BACKEND != 1)")
        }
    }

    /// On a freshly booted simulator the app's first TLS handshake can hang until it times out, and so does every
    /// retry in that process (the server logs "TLS handshake failed: ECONNRESET"). A new process connects at once,
    /// so relaunch before the second try.
    private func signIn(_ email: String) {
        for attempt in 1...2 {
            XCTAssertTrue(app.buttons["Sign in"].waitForExistence(timeout: 20))
            app.buttons["Sign in"].tap()
            let emailField = app.textFields["Email"]
            XCTAssertTrue(emailField.waitForExistence(timeout: 5))
            emailField.enter(email)
            let passwordField = app.secureTextFields["Password"]
            passwordField.enter(DemoAccount.password)
            if RelaunchTests.submitSignIn(in: app, attempts: 1) {
                dismissSavePasswordPrompt()
                return
            }
            if attempt == 1 {
                app.launch()
                signOutIfNeeded()
            }
        }
        XCTFail("sign-in did not reach the tab bar, even after a relaunch")
    }

    /// Opens the Add menu and taps a row. The "Save Password?" sheet can come up over either long after the sign-in.
    private func chooseFromAddMenu(_ label: String) {
        let row = app.buttons[label].firstMatch
        let deadline = Date().addingTimeInterval(20)
        repeat {
            dismissSavePasswordPrompt(within: 0)
            if row.exists && row.isHittable { row.tap(); return }
            let add = app.tabBars.firstMatch.buttons["Add"]
            if !row.exists && add.exists && add.isHittable { add.tap() }
            usleep(500_000)
        } while Date() < deadline
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let shown = [app, springboard].flatMap { $0.buttons.allElementsBoundByIndex.map(\.label) }
        XCTFail("can't tap \(label) in the Add menu; buttons on screen: \(shown.joined(separator: ", "))")
    }

    /// Opens Search food from the Add menu, taps the sheet's Cancel and checks we're back on the
    /// Add menu. Logs the sheet's navigation bar so a failure shows what the button really is.
    private func checkAddFoodCancel() {
        app.buttons["Search food"].tap()
        let bar = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Add to'")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "Add Food sheet did not open")
        print("ADDFOOD-DEBUG bar:\n\(bar.debugDescription)")
        let cancel = bar.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3), "No Cancel button in the Add Food bar")
        cancel.tap()
        let closed = app.buttons["Search food"].waitForExistence(timeout: 5) && !bar.exists
        snap("25a-after-add-food-cancel")
        XCTAssertTrue(closed, "Cancel did not close the Add Food sheet")
    }

    /// Drags open sheets down from the top until the tab bar is reachable again.
    private func swipeAwaySheets() {
        for _ in 0..<5 {
            let sheetOpen = app.navigationBars["Add"].exists
                || app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Add to'")).count > 0
                || app.searchFields.count > 0
            if !sheetOpen { return }
            let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
            top.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
            sleep(1)
        }
    }

    /// iOS offers to save the password after a sign-in; the prompt covers the screen until dismissed.
    private func dismissSavePasswordPrompt(within seconds: TimeInterval = 8) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deadline = Date().addingTimeInterval(seconds)
        repeat {
            for owner in [app, springboard] where owner.buttons["Not Now"].exists {
                owner.buttons["Not Now"].tap()
                // A tap during the sheet's animation can miss: go round again until it's gone.
                if owner.buttons["Not Now"].waitForNonExistence(timeout: 3) { return }
            }
            usleep(250_000)
        } while Date() < deadline
    }

    /// The Supabase session survives relaunches, so a previous test may leave the app signed in.
    /// Loading that session can stall for a minute or more when CI's simulator loses its connection
    /// to Supabase (see RelaunchTests). After 8s the loading screen offers Sign out, which clears the
    /// session on the device without waiting for the network, so use it when it shows.
    private func signOutIfNeeded() {
        let welcome = app.buttons["Create account"]
        let tabBar = app.tabBars.firstMatch
        let loadingSignOut = app.buttons["Sign out"]  // with no tab bar, only the loading screen has one
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !welcome.exists && !tabBar.exists && !loadingSignOut.exists { usleep(250_000) }
        if !welcome.exists && !tabBar.exists {
            snap("00-slow-launch-\(name.filter(\.isLetter))")
            print("LAUNCH-DEBUG no welcome or tabs after relaunch:\n\(app.debugDescription)")
        }
        if loadingSignOut.exists && !tabBar.exists {
            loadingSignOut.tap()
            XCTAssertTrue(welcome.waitForExistence(timeout: 10), "the loading screen's Sign out did not reach the welcome screen")
            return
        }
        guard tabBar.exists else { return }
        tabBar.buttons["More"].tap()
        let signOut = app.buttons["Sign out"]
        _ = signOut.waitForExistence(timeout: 5)
        for _ in 0..<5 where !(signOut.exists && signOut.isHittable) { app.swipeUp() }
        signOut.tap()
        XCTAssertTrue(welcome.waitForExistence(timeout: 15), "sign-out did not return to the welcome screen")
    }

    /// Taps a row of the More list, which is longer than the screen: looks further down first, then back up.
    private func openFromMore(_ name: String) {
        let row = app.buttons[name].firstMatch
        _ = row.waitForExistence(timeout: 3)
        for _ in 0..<5 where !(row.exists && row.isHittable) { app.swipeUp() }
        for _ in 0..<6 where !(row.exists && row.isHittable) { app.swipeDown() }
        XCTAssertTrue(row.exists, "\(name) isn't in More")
        row.tap()
    }

    private func snap(_ name: String) {
        // The "Save Password?" sheet can come up long after the sign-in and cover whatever is tapped next.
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
