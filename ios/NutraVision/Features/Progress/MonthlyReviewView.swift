import NutraCore
import SwiftUI

/// The last finished month in plain words, for the person themselves. Earlier months are a tap away.
struct MonthlyReviewView: View {
    private struct Loaded {
        let back: Int
        let input: MonthlyReview.Input
    }

    @Environment(AppModel.self) private var app
    @AppStorage(GlucoseUnit.storageKey) private var glucoseUnit = GlucoseUnit.localDefault
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault
    /// How many months ago; 1 is the last one that is over.
    @State private var back = 1
    @State private var loaded: Loaded?
    @State private var error: String?
    @State private var exported: ExportFile?

    private static let note = "Worked out from what was logged, and not checked by NutraVision. Not medical advice."

    private var month: DayWindow { MonthlyReview.month(back, before: Date()) }
    private var period: String { month.start.formatted(.dateTime.month(.wide).year()) }

    private var review: MonthlyReview? {
        guard let loaded, loaded.back == back else { return nil }
        return MonthlyReview(loaded.input, now: Date(), formatGlucose: { glucoseUnit.format($0) }, formatWeight: { unit.format(kg: $0) })
    }

    var body: some View {
        let review = self.review
        ScrollView {
            VStack(spacing: 16) {
                stepper
                if let error {
                    InlineError(message: error) { Task { await load() } }
                }
                if let review {
                    content(review)
                } else {
                    EmptyNote("", loaded: false, failed: error != nil).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding()
        }
        .toolTitle("Monthly review", subject: nil)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { shareMenu(review) }
        }
        .sheet(item: $exported, onDismiss: { MonthlyReviewFile.remove() }) { ShareSheet(url: $0.url) }
        .task(id: "\(back)|\(app.logsVersion)|\(app.weightsVersion)|\(app.vitalsVersion)|\(app.symptomsVersion)") { await load() }
        .refreshable { await load() }
    }

    private var stepper: some View {
        HStack {
            Button { step(1) } label: { Image(systemName: "chevron.left").padding(8) }
                .accessibilityLabel("Previous month")
            Spacer()
            Text(period).font(.headline)
            Spacer()
            Button { step(-1) } label: { Image(systemName: "chevron.right").padding(8) }
                .accessibilityLabel("Next month")
                .disabled(back == 1)
        }
        .buttonStyle(.borderless)
    }

    private func step(_ n: Int) {
        error = nil
        back = max(1, back + n)
    }

    // MARK: Content

    @ViewBuilder private func content(_ review: MonthlyReview) -> some View {
        if review.isEmpty {
            ContentUnavailableView("Nothing logged in \(period)", systemImage: "calendar", description: Text(back == 1 ? nextText : "Try another month."))
        } else {
            ForEach(review.sections) { section in
                ReportCard(title: section.title) { ForEach(section.lines, id: \.self) { Text($0).font(.subheadline) } }
            }
            if !review.suggestions.isEmpty { ideas(review.suggestions) }
            Text("\(beforeText) \(back == 1 ? nextText + " " : "")\(Self.note)")
                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var beforeText: String {
        "\"Before\" means the \(month.days) days before \(month.start.formatted(.dateTime.month(.wide).day()))."
    }

    private var nextText: String {
        let next = MonthlyReview.month(0, before: Date())
        return "\(next.start.formatted(.dateTime.month(.wide)))'s review is ready on \(next.end.formatted(.dateTime.month(.wide).day()))."
    }

    private func ideas(_ suggestions: [MonthlyReview.Suggestion]) -> some View {
        ReportCard(title: suggestions.count == 1 ? "An idea for next month" : "Ideas for next month") {
            ForEach(suggestions) { idea in
                NavigationLink { destination(idea.place) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: icon(idea.place)).foregroundStyle(Theme.accent2).frame(width: 24).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(idea.place)).font(.subheadline.weight(.semibold))
                            Text(idea.text).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    .multilineTextAlignment(.leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func title(_ place: MonthlyReview.Place) -> String {
        switch place {
        case .visitSummary: return "Visit summary"
        case .recipes: return "Recipes"
        case .vitals: return "Vitals"
        case .calorieCheck: return "Check my calorie target"
        case .reminders: return "Reminders"
        }
    }

    private func icon(_ place: MonthlyReview.Place) -> String {
        switch place {
        case .visitSummary: return "stethoscope"
        case .recipes: return "fork.knife"
        case .vitals: return "heart.text.square"
        case .calorieCheck: return "scalemass"
        case .reminders: return "bell"
        }
    }

    @ViewBuilder private func destination(_ place: MonthlyReview.Place) -> some View {
        switch place {
        case .visitSummary: if let profile = app.profile { VisitSummaryView(patient: profile) }
        case .recipes: RecipesView()
        case .vitals: VitalsView()
        case .calorieCheck: CalorieCheckView()
        case .reminders: RemindersView()
        }
    }

    // MARK: Sharing

    private var shareNote: String { "\(beforeText) \(Self.note)" }

    @ViewBuilder private func shareMenu(_ review: MonthlyReview?) -> some View {
        if let review, !review.isEmpty {
            Menu {
                ShareLink(item: review.text(title: "Monthly review", period: period, note: shareNote)) {
                    Label("Share as text", systemImage: "text.alignleft")
                }
                Button { sharePDF(review) } label: { Label("Share as PDF", systemImage: "doc.richtext") }
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
            }
        }
    }

    private func sharePDF(_ review: MonthlyReview) {
        do {
            exported = ExportFile(url: try MonthlyReviewFile.write(review, month: month, period: period, note: shareNote))
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: Loading

    private func load() async {
        let back = self.back
        guard let profile = app.profile else { return }
        do {
            let input = try await Backend.shared.monthlyReview(for: profile, back: back)
            guard !Task.isCancelled, back == self.back else { return }  // moved to another month meanwhile
            loaded = Loaded(back: back, input: input)
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }
}

extension Backend {
    func monthlyReview(for profile: ProfileRow, back: Int, now: Date = Date()) async throws -> MonthlyReview.Input {
        let id = profile.id
        let month = MonthlyReview.month(back, before: now)
        let from = month.previous().start, end = month.end
        async let foodRows = self.foodLogs(userId: id, from: from, to: end)
        async let workoutRows = self.workouts(userId: id, from: from, to: end)
        async let weightRows = self.weights(userId: id, from: from, to: end)
        async let vitalRows = self.ifAvailable { try await self.vitals(userId: id, from: from, to: end) }
        async let symptomRows = self.ifAvailable { try await self.symptoms(userId: id, from: from, to: end) }
        let check = back == 1 ? try await calorieCheck(for: profile, now: now) : nil
        let vitals = try await vitalRows
        return MonthlyReview.Input(
            month: month, days: try await foodRows.loggedDays,
            workouts: try await workoutRows.map { .init(at: $0.startedAt, minutes: $0.durationMin, kcal: $0.kcal) },
            weighIns: try await weightRows.map(\.weighIn),
            bloodPressure: vitals.compactMap { v in
                guard let systolic = v.systolic, let diastolic = v.diastolic else { return nil }
                return (at: v.measuredAt, systolic: systolic, diastolic: diastolic)
            },
            glucose: vitals.compactMap { v in v.glucoseMgDl.map { (at: v.measuredAt, mgDl: $0) } },
            symptoms: try await symptomRows.map(\.loggedAt),
            plan: profile.intakePlan, addsExercise: profile.addExerciseKcal, check: check)
    }

    /// A server without readings or symptoms yet still gives a review of the rest.
    private func ifAvailable<Row: Sendable>(_ fetch: @MainActor () async throws -> [Row]) async throws -> [Row] {
        do { return try await fetch() } catch BackendError.notAvailable { return [] }
    }
}
