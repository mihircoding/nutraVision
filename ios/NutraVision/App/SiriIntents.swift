import AppIntents
import NutraCore

extension Notification.Name {
    /// Siri saved a drink, so a screen with today's total is out of date.
    static let drinkLoggedBySiri = Notification.Name("drinkLoggedBySiri")
}

/// Something Siri should say instead of a result.
private struct SiriProblem: Error, CustomLocalizedStringResourceConvertible {
    let text: String
    var localizedStringResource: LocalizedStringResource { "\(text)" }

    /// The signed-in patient's profile. Siri may start the app without its screens, so `AppModel` isn't there to ask.
    @MainActor
    static func patient() async throws -> ProfileRow {
        guard let id = Backend.shared.userId else { throw SiriProblem(text: "Open NutraVision and sign in first.") }
        DiarySync.shared.resume(userId: id)
        let profile = try await explaining { try await Backend.shared.profile(id: id) }
        if profile.savedCopy == nil { DiarySync.shared.start(with: profile) }
        guard profile.role == .patient else { throw SiriProblem(text: "Only patients have a diary in NutraVision.") }
        guard profile.heightCm != nil else { throw SiriProblem(text: "Open NutraVision and finish setting up first.") }
        return profile
    }

    /// Siri reads out only errors of this kind; for any other it says that something went wrong.
    @MainActor
    static func explaining<T>(_ work: @MainActor () async throws -> T) async throws -> T {
        do { return try await work() } catch { throw SiriProblem(text: error.localizedDescription) }
    }
}

// MARK: - Diary

/// The amounts the Dashboard offers.
enum WaterAmount: Int, AppEnum {
    case small = 150
    case glass = 250
    case bottle = 500

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Amount of water"
    static let caseDisplayRepresentations: [WaterAmount: DisplayRepresentation] = [
        .small: DisplayRepresentation(title: "150 ml", synonyms: ["a small glass"]),
        .glass: DisplayRepresentation(title: "250 ml", synonyms: ["a glass"]),
        .bottle: DisplayRepresentation(title: "500 ml", synonyms: ["a bottle"]),
    ]
}

struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log water"
    static let description: IntentDescription? = IntentDescription("Adds a drink of water to today's fluids.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "Amount", requestValueDialog: "How much water?")
    var amount: WaterAmount

    static var parameterSummary: some ParameterSummary { Summary("Log \(\.$amount) of water") }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let profile = try await SiriProblem.patient()
        let drink = FluidLogRow(userId: profile.id, loggedAt: Date(), ml: Double(amount.rawValue))
        try await SiriProblem.explaining { _ = try await Backend.shared.insertFluid(drink) }
        NotificationCenter.default.post(name: .drinkLoggedBySiri, object: nil)
        // Saved by now, so a total that doesn't load must not read as a failure: it would be logged twice.
        let day = Backend.dayInterval(Date())
        // Without a connection Siri's time would run out waiting for one.
        let waits = DiarySync.shared.waiting.contains { $0.rowId == drink.id }
        let drinks = waits ? DiarySync.shared.known(\.fluids, from: day.start, to: day.end)
            : try? await Backend.shared.fluids(userId: profile.id, from: day.start, to: day.end)
        let total = drinks?.reduce(0) { $0 + $1.ml }
        let text = DrinkLogged.text(ml: drink.ml, totalMl: total, limitMl: profile.fluidLimitMl)
            + (waits ? " It's saved on your iPhone and will sync when you're connected." : "")
        return .result(dialog: "\(text)")
    }
}

struct CaloriesLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Calories left today"
    static let description: IntentDescription? = IntentDescription("Says how many calories are left of today's goal.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let profile = try await SiriProblem.patient()
        let day = DayModel(userId: profile.id, date: Date())
        try await SiriProblem.explaining { try await day.load() }
        guard day.loaded else { throw SiriProblem(text: "Today's diary didn't load. Please try again.") }
        let goal = AppModel.goalKcal(targets: profile.targets, addExerciseKcal: profile.addExerciseKcal, day: day)
        let text = CaloriesToday(eaten: day.consumed.kcal, goal: goal).spoken
        return .result(dialog: "\(text)")
    }
}

// MARK: - Screens

struct OpenBarcodeScanIntent: AppIntent {
    static let title: LocalizedStringResource = "Open barcode scan"
    static let description: IntentDescription? = IntentDescription("Opens the barcode scanner.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AddRequests.shared.open(.barcode)
        return .result()
    }
}

struct OpenPhotoScanIntent: AppIntent {
    static let title: LocalizedStringResource = "Open photo scan"
    static let description: IntentDescription? = IntentDescription("Opens the camera to estimate a meal from a photo.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AddRequests.shared.open(.photo)
        return .result()
    }
}

struct ScanMenuIntent: AppIntent {
    static let title: LocalizedStringResource = "Scan a menu"
    static let description: IntentDescription? = IntentDescription("Opens the camera to read a restaurant menu.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AddRequests.shared.open(.menu)
        return .result()
    }
}

// MARK: - Phrases

/// Work in Siri, Spotlight and the Shortcuts app without any setup. Every phrase has to name the app.
struct NutraVisionShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogWaterIntent(),
                    phrases: ["Log water in \(.applicationName)", "Log \(\.$amount) of water in \(.applicationName)",
                              "Add water to \(.applicationName)"],
                    shortTitle: "Log water", systemImageName: "drop.fill")
        AppShortcut(intent: CaloriesLeftIntent(),
                    phrases: ["How many calories do I have left in \(.applicationName)", "Calories left in \(.applicationName)",
                              "Ask \(.applicationName) how many calories I have left"],
                    shortTitle: "Calories left", systemImageName: "flame")
        AppShortcut(intent: OpenBarcodeScanIntent(),
                    phrases: ["Open barcode scan in \(.applicationName)", "Scan a barcode with \(.applicationName)"],
                    shortTitle: "Barcode", systemImageName: "barcode.viewfinder")
        AppShortcut(intent: OpenPhotoScanIntent(),
                    phrases: ["Open photo scan in \(.applicationName)", "Scan my meal with \(.applicationName)"],
                    shortTitle: "Photo scan", systemImageName: "camera")
        AppShortcut(intent: ScanMenuIntent(),
                    phrases: ["Scan a menu with \(.applicationName)", "Scan a menu in \(.applicationName)"],
                    shortTitle: "Menu scan", systemImageName: "menucard")
    }
}
