import NutraCore
import SwiftUI

/// A timer for 12 to 16 hours without food, for those it can't be expected to harm. It counts time and nothing else:
/// no streaks, no scores, and stopping early is as easy as starting.
struct FastingView: View {
    private enum Offer: Equatable { case checking, allowed, blocked(BodyToolBlock), failed(String) }

    @Environment(AppModel.self) private var app
    private var model: FastingModel { .shared }
    /// Moves on while the screen is open, so a fast that reaches its end is shown as ended.
    @State private var now = Date()
    @State private var offer = Offer.checking
    @State private var error: String?
    @State private var busy = false
    @State private var adjusting: FastRow?
    @AppStorage("fasting.plan") private var plan = FastingPlan.twelve
    @AppStorage(FastingConsent.key) private var askedDoctorAbout = ""
    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.localDefault

    private var conditions: [String] { app.profile?.conditions ?? [] }
    private var needsDoctor: [String] { FastingRules.askDoctor(conditions) }
    private var doctorAgreed: Bool { needsDoctor.isEmpty || askedDoctorAbout == FastingConsent.text(conditions) }

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            Section {
                if let fast = model.running(at: now) {
                    RunningFast(fast: fast.span, now: now, busy: busy,
                                onStop: { act { try await model.stop(fast) } }, onAdjust: { adjusting = fast })
                } else {
                    EmptyNote("No fast running", loaded: model.isLoaded, failed: error != nil)
                }
            }
            offerSections
            safety
            history
        }
        .navigationTitle("Fasting timer")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $adjusting) { fast in
            AdjustFastStart(fast: fast, previousEnd: previousEnd(before: fast))
        }
        .task(id: reloadKey) { await load() }
        .refreshable { await load() }
        .task {
            while !Task.isCancelled {
                now = Date()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    /// Whatever can change whether fasting is offered.
    private var reloadKey: String {
        let profile = app.profile
        return "\(app.weightsVersion)|\(app.logsVersion)|\(conditions)|\(profile?.birthDate ?? "")|\(profile?.weightKg ?? 0)|\(profile?.heightCm ?? 0)"
    }

    // MARK: Starting

    @ViewBuilder private var offerSections: some View {
        switch offer {
        case .checking:
            Section { EmptyNote("", loaded: false, failed: false) }
        case .failed(let message):
            Section { InlineError(message: message) { Task { await load() } } }
        case .blocked(let block):
            Section {
                Label {
                    Text(block.text(for: .fasting) { weightUnit.format(kg: $0) })
                } icon: {
                    Image(systemName: "heart.text.square").foregroundStyle(Theme.accent2)
                }
                .font(.subheadline)
                if block == .profileIncomplete, let profile = app.profile {
                    NavigationLink("Open Profile & Goals") { ProfileGoalsView(profile: profile) }
                }
            }
        case .allowed:
            if model.isLoaded, model.running(at: now) == nil, app.profile?.offers(.fasting) == true {
                if doctorAgreed { startSection } else { doctorSection }
            }
            remindersSection
        }
    }

    private var startSection: some View {
        let earliest = FastingRules.earliestStart(plan, after: model.fasts.prefix(10).map(\.span), now: now)
        let wait = earliest > now
        return Section {
            Picker("Plan", selection: $plan) {
                ForEach(FastingPlan.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Button("Start fasting") { act { try await model.start(plan) } }
                .disabled(busy || wait)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(plan.hours) hours without food, then \(plan.eatingHours) hours for your usual meals. Water is fine the whole time.")
                if wait {
                    Text("You fasted a short while ago, so eat first. This plan can start at \(earliest.formatted(date: .omitted, time: .shortened)).")
                }
            }
        }
    }

    private var doctorSection: some View {
        Section {
            Label {
                Text("Ask your doctor first. Fasting can cause low blood sugar if you take insulin or some diabetes tablets, and can be a strain with \(names).")
            } icon: {
                Image(systemName: "stethoscope").foregroundStyle(Theme.moderation)
            }
            Button("My doctor said fasting is OK for me") { askedDoctorAbout = FastingConsent.text(conditions) }
        } header: {
            Text("Before you start")
        } footer: {
            Text("Also ask whether your medicines or their times should change. Never change them on your own.")
        }
    }

    private var names: String {
        needsDoctor.map { ConditionCatalog.condition(id: $0).name.lowercasedFirst }.formatted(.list(type: .or))
    }

    private var remindersSection: some View {
        Section {
            ForEach(FastingReminder.allCases, id: \.self) { reminder in
                FastingReminderToggle(reminder: reminder) {
                    if let fast = model.running() { await FastingReminder.schedule(for: fast.span) }
                }
            }
        } header: {
            Text("Remind me")
        } footer: {
            Text("Reminders don't mention fasting, because others may see your lock screen.")
        }
    }

    // MARK: Notes

    private var safety: some View {
        Section {
            Text("Stop and eat whenever you want or need to. You don't have to finish a fast.")
            Text("If you feel shaky, sweaty, confused or faint, stop now and have something sugary, such as half a cup of juice. Get medical help if it doesn't pass.")
            Text("If you have or had an eating disorder, or food is on your mind a lot, fasting can do harm. Please don't use this timer, and talk to your doctor or someone you trust.")
            Text("Ask your doctor first if you take any medicine with food, are breastfeeding or are recovering from an illness.")
            SourceLink(source: AdviceSources.glucose[1])
        } header: {
            Text("Please read")
        } footer: {
            Text("Only you can see your fasts. Doctors you share with can't.")
        }
        .font(.subheadline)
    }

    @ViewBuilder private var history: some View {
        let past = model.fasts.filter { !$0.span.isRunning(at: now) }
        if !past.isEmpty {
            Section("Past fasts") {
                ForEach(past) { fast in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(fast.startedAt, format: .dateTime.weekday(.abbreviated).day().month())
                            Text("\(fast.startedAt.formatted(date: .omitted, time: .shortened)) to \(fast.span.end.formatted(date: .omitted, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(FastingSpan.text(fast.span.elapsed(at: now))).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .swipeActions {
                        Button(role: .destructive) { act { try await model.delete(fast) } } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func previousEnd(before fast: FastRow) -> Date? {
        model.fasts.filter { $0.id != fast.id && $0.startedAt <= fast.startedAt }.map(\.span.end).max()
    }

    private func act(_ work: @escaping () async throws -> Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work()
                error = nil
                now = Date()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func load() async {
        do {
            try await model.load()
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        do {
            let block = try await app.block(for: .fasting)
            offer = block.map { Offer.blocked($0) } ?? Offer.allowed
        } catch {
            if Task.isCancelled { return }
            // Not knowing is no reason to offer it.
            offer = .failed("Couldn't check whether fasting is right for you. \(error.localizedDescription)")
        }
    }
}

private extension String {
    /// "Type 2 diabetes" inside a sentence.
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

private struct RunningFast: View {
    let fast: FastingSpan
    let now: Date
    let busy: Bool
    let onStop: () -> Void
    let onAdjust: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fasting for \(FastingSpan.text(fast.elapsed(at: now)))").font(.title3.bold()).monospacedDigit()
                Text("Started \(fast.start.formatted(date: .abbreviated, time: .shortened)). Ends \(fast.plannedEnd.formatted(date: .abbreviated, time: .shortened)).")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            ProgressView(value: fast.progress(at: now)).tint(Theme.accent2).accessibilityHidden(true)
            HStack {
                Button("End fast", action: onStop).buttonStyle(.borderedProminent).tint(Theme.accent2)
                Button("Change start", action: onAdjust).buttonStyle(.bordered)
            }
            .disabled(busy)
        }
        .padding(.vertical, 4)
    }
}

private struct AdjustFastStart: View {
    let fast: FastRow
    let previousEnd: Date?

    @Environment(\.dismiss) private var dismiss
    @State private var start: Date
    @State private var range: ClosedRange<Date>
    @State private var saving = false
    @State private var error: String?

    init(fast: FastRow, previousEnd: Date?) {
        self.fast = fast
        self.previousEnd = previousEnd
        _start = State(initialValue: fast.startedAt)
        _range = State(initialValue: fast.span.startRange(now: Date(), previousEnd: previousEnd))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Started", selection: $start, in: range)
                } footer: {
                    Text("For when you forgot to start the timer, or started it too soon.")
                }
                if let error { Section { InlineError(message: error) { save() } } }
            }
            .navigationTitle("Change start")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving) }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                try await FastingModel.shared.setStart(fast, to: min(max(start, range.lowerBound), range.upperBound))
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct FastingReminderToggle: View {
    let reminder: FastingReminder
    let onChange: () async -> Void
    @AppStorage private var on: Bool
    @State private var denied = false

    init(reminder: FastingReminder, onChange: @escaping () async -> Void) {
        self.reminder = reminder
        self.onChange = onChange
        _on = AppStorage(wrappedValue: false, reminder.key)
    }

    var body: some View {
        Toggle(reminder.title, isOn: $on)
            .tint(Theme.accent)
            .onChange(of: on) { _, isOn in
                Task {
                    if isOn, !(await DailyReminder.requestPermission()) {
                        on = false
                        denied = true
                        return
                    }
                    if isOn { denied = false }
                    await onChange()
                }
            }
        if denied {
            Text("Notifications are off for NutraVision. Turn them on in Settings to get reminders.")
                .font(.footnote).foregroundStyle(Theme.bad)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
        }
    }
}
