import NutraCore
import SwiftUI

/// The calories left today and safety warnings, then the cards the person chose, or a few that suit their conditions.
struct DashboardView: View {
    @Environment(AppModel.self) private var app
    @State private var weights: [WeightLogRow] = []
    @State private var weightsLoaded = false
    @State private var weightError: String?
    @State private var glassesMode: GlassesSource?
    @State private var careTeam = CareTeamModel()
    @State private var steps: Int?
    @State private var activeKcal: Double?
    /// The food of the last 90 days before today, nil until it arrives; today's logs come live from `app.today`.
    @State private var earlierDays: [LoggedDay]?
    @State private var earlierFailed = false
    /// The newest blood pressure and blood sugar readings from the last 30 days.
    @State private var latestBloodPressure: VitalLogRow?
    @State private var latestGlucose: VitalLogRow?
    /// The newest symptom diary entry from the last 30 days.
    @State private var latestSymptom: SymptomLogRow?
    @State private var editing = false
    /// The person's own choice of cards; "" until they make one.
    @AppStorage private var savedCards: String

    init() {
        _savedCards = AppStorage(wrappedValue: "", DashboardLayout.key(Backend.shared.userId))
    }

    private var uses: DashboardCard.Uses {
        var uses = DashboardCard.Uses()
        uses.vitals = latestBloodPressure != nil || latestGlucose != nil
        uses.symptoms = latestSymptom != nil
        uses.fluidLimit = app.profile?.fluidLimitMl != nil
        uses.mealGoals = app.profile?.goalSettings.mealSplit != nil
        return uses
    }

    private var cards: [DashboardCard] {
        DashboardCard.shown(saved: savedCards, conditions: app.profile?.conditions ?? [], uses: uses)
    }

    /// Nil until the weigh-ins and the food log have arrived.
    private var cautions: [WeightPlanAnalysis.Caution]? {
        guard weightsLoaded, let earlierDays, let profile = app.profile else { return nil }
        return profile.planCautions(weighIns: weights.map(\.weighIn), days: earlierDays, now: Date())
    }

    /// Today's food and exercise have arrived; before that a 0 would be a guess.
    private var loaded: Bool { app.today?.loaded == true }
    private var goal: Double { app.goalKcal(for: app.today) }
    private var remaining: Double { goal - (app.today?.consumed.kcal ?? 0) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    careTeamBanner
                    if let profile = app.profile {
                        DashboardWarnings(profile: profile, day: app.today, weighIns: weights.map(\.weighIn), cautions: cautions ?? [],
                                          bloodPressure: latestBloodPressure, glucose: latestGlucose, shown: cards)
                    }
                    // Even with the weight card hidden: without weigh-ins there is no warning about a sudden gain.
                    if let weightError {
                        InlineError(message: weightError) { Task { await loadWeights() } }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ring
                    handsFreeButton
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .controlSize(.large)
                    HowToCard()
                    if let profile = app.profile {
                        ForEach(cards) { card($0, profile) }
                    }
                    AppleHealthCard()
                }
                .padding()
            }
            .navigationTitle("Dashboard")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = true } label: { Label("Edit dashboard", systemImage: "slider.horizontal.3") }
                }
            }
            .sheet(isPresented: $editing) {
                DashboardEditor(saved: $savedCards, conditions: app.profile?.conditions ?? [], uses: uses)
            }
            .refreshable {
                await app.refresh()
                await careTeam.load()
                await loadWeights()
                await loadEarlierLogs()
                await loadVitals()
                await loadSymptoms()
            }
            // Re-fetched when the day rolls over, so yesterday moves into the history.
            .task(id: DayKey.key(for: app.today?.date ?? Date())) { await loadEarlierLogs() }
            .task(id: app.weightsVersion) { await loadWeights() }
            .task(id: app.vitalsVersion) { await loadVitals() }
            .task(id: app.symptomsVersion) { await loadSymptoms() }
            .task(id: app.today?.consumed.kcal) { await loadHealth() }  // display only, not added to the goal
            .onAppear { Task { await loadHealth() } }  // after connecting from More
            .onAppear { Task { await careTeam.load() } }  // reload when returning from Care Team
            .fullScreenCover(item: $glassesMode) { mode in GlassesModeView(useGlasses: mode == .glasses) }
        }
    }

    // MARK: Cards

    @ViewBuilder private func card(_ card: DashboardCard, _ profile: ProfileRow) -> some View {
        switch card {
        case .checkIn: CheckInCard(profile: profile, day: app.today, week: lastWeek)
        case .nutrients: NutrientsCard(profile: profile, day: app.today)
        case .meals: MealGoalsCard(profile: profile, day: app.today)
        case .vitals: VitalsCard(bloodPressure: latestBloodPressure, glucose: latestGlucose, pregnant: profile.isPregnant)
        case .symptoms: SymptomCard(latest: latestSymptom)
        case .fluids: FluidCard()
        case .weight: if weightsLoaded { WeightCard(weights: weights) }
        case .activity: ActivityCard(exerciseKcal: loaded ? app.today?.exerciseKcal : nil, steps: steps, activeKcal: activeKcal)
        case .streak:
            // Counting days can push someone who should be gentle with themselves.
            if loaded, let cautions, cautions.isEmpty { StreakCard(days: streak, loggedToday: app.today?.logs.isEmpty == false) }
        }
    }

    private var lastWeek: [LoggedDay]? {
        let window = DayWindow.last(7, before: Date())
        return earlierDays?.filter { window.contains($0.day) } ?? (earlierFailed ? [] : nil)
    }

    private var streak: Int {
        LoggingStreak.days(logged: (earlierDays ?? []).map(\.day) + (app.today?.logs.map(\.loggedAt) ?? []), today: Date())
    }

    @ViewBuilder private var careTeamBanner: some View {
        if let text = careTeam.bannerText {
            NavigationLink { CareTeamView() } label: {
                HStack {
                    Image(systemName: "person.2.fill")
                    Text(text).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption)
                }
                .foregroundStyle(.white)
                .padding(12)
                .background(Theme.accent2, in: RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
        }
    }

    /// Without the Meta SDK (docs/GLASSES.md) there is nothing to choose: straight to the phone camera.
    @ViewBuilder private var handsFreeButton: some View {
        #if canImport(MWDATCore)
        Menu {
            Button("Meta glasses", systemImage: "eyeglasses") { glassesMode = .glasses }
            Button("Phone camera", systemImage: "iphone") { glassesMode = .phone }
        } label: {
            Label("Glasses Mode", systemImage: "eyeglasses").font(.headline).frame(maxWidth: .infinity)
        }
        #else
        Button { glassesMode = .phone } label: {
            Label("Hands-free scan", systemImage: "mic.fill").font(.headline).frame(maxWidth: .infinity)
        }
        #endif
    }

    private var ring: some View {
        let fraction = goal > 0 ? min(max((app.today?.consumed.kcal ?? 0) / goal, 0), 1) : 0
        return VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 16)
                Circle().trim(from: 0, to: fraction)
                    .stroke(loaded && remaining < 0 ? Theme.bad : Theme.accent, style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack {
                    Text(loaded ? "\(Int(abs(remaining).rounded()))" : "–").font(.system(size: 40, weight: .bold))
                    Text(loaded && remaining < 0 ? "kcal over" : "kcal remaining").font(.footnote).foregroundStyle(.secondary)
                }
                .lineLimit(1).minimumScaleFactor(0.4)  // the ring doesn't grow with the text
                .padding(.horizontal, 20)
            }
            .frame(width: 180, height: 180)
            if loaded { Text(goalText).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center) }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    /// The exercise card may be hidden, so say when exercise raised the goal.
    private var goalText: String {
        let text = "Today's goal: \(TrendNutrient.calories.format(goal))"
        let exercise = app.countedExerciseKcal(for: app.today)
        return exercise > 0 ? "\(text), with \(Int(exercise.rounded()).formatted()) from exercise" : text
    }

    // MARK: Loading

    /// Best effort: without it the check-in only talks about today, and the streak stays hidden.
    private func loadEarlierLogs() async {
        guard let userId = Backend.shared.userId else { return }
        let window = DayWindow.last(90, before: Date())
        if let logs = try? await Backend.shared.foodLogs(userId: userId, from: window.start, to: window.end) {
            earlierDays = logs.loggedDays
            earlierFailed = false
        } else if !Task.isCancelled {
            earlierFailed = true
        }
    }

    /// Best effort: without it the card shows "Tap to log".
    private func loadVitals() async {
        guard let userId = Backend.shared.userId else { return }
        let now = Date()
        guard let rows = try? await Backend.shared.vitals(userId: userId, from: now.addingTimeInterval(-30 * 86_400),
                                                           to: now.addingTimeInterval(86_400)) else { return }
        latestBloodPressure = rows.last { $0.kind == .bloodPressure }
        latestGlucose = rows.last { $0.kind == .glucose }
    }

    /// Best effort: without it the card shows the prompt to log.
    private func loadSymptoms() async {
        guard let userId = Backend.shared.userId else { return }
        let now = Date()
        guard let rows = try? await Backend.shared.symptoms(userId: userId, from: now.addingTimeInterval(-30 * 86_400),
                                                             to: now.addingTimeInterval(86_400)) else { return }
        latestSymptom = rows.last
    }

    private func loadHealth() async {
        steps = await HealthSync.shared.todaySteps()
        activeKcal = await HealthSync.shared.todayActiveKcal()
    }

    private func loadWeights() async {
        guard let userId = Backend.shared.userId else { return }
        let now = Date()
        let from = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
        do {
            weights = try await Backend.shared.weights(userId: userId, from: from, to: now.addingTimeInterval(86_400))
            weightsLoaded = true
            weightError = nil
        } catch {
            if Task.isCancelled { return }
            weightError = error.localizedDescription
        }
    }
}
