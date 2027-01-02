import NutraCore
import SwiftUI

/// A higher calorie goal on some weekdays, such as training days, with the week's average kept at the target.
struct WeekdayGoalsView: View {
    @Environment(AppModel.self) private var app
    @State private var days: Set<Int> = []
    @State private var extra = 200.0
    /// Nil until the weigh-ins and the food log arrived: some reasons not to offer this only show there.
    @State private var cautions: [WeightPlanAnalysis.Caution]?
    @State private var loadError: String?
    @State private var saving = false
    @State private var saved = false
    @State private var error: String?
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault

    private var draft: HigherDays? { HigherDays(days: days, extraKcal: extra) }

    var body: some View {
        Form {
            if let profile = app.profile {
                if !profile.backendHasGoalSettings {
                    Section { Text(Backend.noGoalSettings).foregroundStyle(.secondary) }
                } else if let block = block(profile) {
                    blocked(block, profile)
                } else if let loadError {
                    Section { InlineError(message: loadError) { Task { await load() } } }
                } else if cautions == nil {
                    ProgressView().frame(maxWidth: .infinity)
                } else {
                    editor(profile)
                }
            }
        }
        .navigationTitle("Goals by weekday")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard let chosen = app.profile?.goalSettings.higherDays else { return }
            days = chosen.days
            extra = chosen.extraKcal
        }
        .task { await load() }
        .onChange(of: draft) { saved = false }
    }

    private func block(_ profile: ProfileRow) -> DayGoals.Block? {
        if let block = profile.goalOwner.block() { return block }
        if let cautions, !cautions.isEmpty { return .cautions(cautions) }
        return nil
    }

    // MARK: Not offered

    @ViewBuilder private func blocked(_ block: DayGoals.Block, _ profile: ProfileRow) -> some View {
        Section {
            switch block {
            case .setByDoctor:
                Text("Your doctor set your calorie goal, so it stays the same every day. If you'd like more on some days, such as training days, ask them.")
            case .noRoom:
                Text("Your calorie goal is close to the lowest NutraVision sets, so there is nothing to move from one day to another.")
            case .cautions(let list):
                Text("The same goal every day is the safer choice right now, so goals by weekday aren't offered.")
                ForEach(Array(list.enumerated()), id: \.offset) { _, caution in
                    CareNote(text: caution.text(forDoctor: false) { unit.format(kg: $0) })
                }
            }
        }
        if profile.goalSettings.higherDays != nil {
            Section {
                Button("Use the same goal every day") { Task { await save(nil) } }.disabled(saving)
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            } footer: {
                Text(profile.dayGoals.varies ? "Some days still have a higher goal and others a lower one."
                     : "The days you chose before are paused. They come back if this changes.")
            }
        }
    }

    // MARK: Editor

    @ViewBuilder private func editor(_ profile: ProfileRow) -> some View {
        let goals = profile.goalOwner.goals(draft)
        Section {
            ForEach(WeekdayNames.inOrder, id: \.number) { day in
                dayRow(day.number, day.name, goal: goals.byWeekday?[day.number - 1] ?? goals.average)
            }
        } header: {
            Text("Days with more")
        } footer: {
            Text(days.count == 7 ? "Leave at least one day out: the others make up for the higher ones."
                 : "The week still averages \(kcal(profile.targets.kcal)) a day. No day goes below a safe minimum.")
        }
        Section {
            VStack(alignment: .leading) {
                Text("\(kcal(extra)) more on those days").font(.subheadline)
                Slider(value: $extra, in: HigherDays.extraRange, step: 25)
                    .accessibilityLabel("Extra calories")
                    .accessibilityValue(kcal(extra))
            }
        } footer: {
            Text((isHeldBack(goals) ? "The difference is smaller than you asked for, so the other days don't get too low. " : "")
                 + "Only the calorie goal changes. Protein, carbs, fat and your limits stay the same every day.")
        }
        Section {
            if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            Button { Task { await save(draft) } } label: {
                if saving { ProgressView() } else if saved { Label("Saved", systemImage: "checkmark") } else { Text("Save") }
            }
            .disabled(saving || draft == nil || draft == profile.goalSettings.higherDays)
            if profile.goalSettings.higherDays != nil {
                Button("Use the same goal every day") { Task { await save(nil) } }.disabled(saving)
            }
        }
    }

    private func dayRow(_ number: Int, _ name: String, goal: Double) -> some View {
        let isHigher = days.contains(number)
        return Button {
            if isHigher { days.remove(number) } else { days.insert(number) }
        } label: {
            HStack {
                Image(systemName: isHigher ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isHigher ? Theme.accent : Color.secondary)
                    .accessibilityHidden(true)
                Text(name).foregroundStyle(Color.primary)
                Spacer()
                Text(kcal(goal)).monospacedDigit().foregroundStyle(Color.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isHigher ? .isSelected : [])
        .accessibilityIdentifier("weekday-\(number)")
    }

    private func isHeldBack(_ goals: DayGoals) -> Bool {
        goals.byWeekday?.max().map { $0 - goals.average < extra - 1 } ?? false
    }

    private func kcal(_ value: Double) -> String { TrendNutrient.calories.format(value) }

    // MARK: Actions

    private func load() async {
        guard let profile = app.profile else { return }
        let now = Date()
        let window = DayWindow.last(WeightTrend.paceDays, before: now)
        let weightsFrom = now.addingTimeInterval(-Double(RapidWeightLoss.lookbackDays) * 86_400)
        do {
            let weights = try await Backend.shared.weights(userId: profile.id, from: weightsFrom, to: Backend.dayInterval(now).end)
            let logs = try await Backend.shared.foodLogs(userId: profile.id, from: window.start, to: window.end)
            cautions = profile.planCautions(weighIns: weights.map(\.weighIn), days: logs.loggedDays, now: now)
            loadError = nil
        } catch {
            if Task.isCancelled { return }
            loadError = error.localizedDescription
        }
    }

    private func save(_ higher: HigherDays?) async {
        saving = true
        error = nil
        do {
            try await app.changeGoalSettings { $0.higherDays = higher }
            if higher == nil { days = [] }
            saved = higher != nil
        } catch {
            self.error = error.localizedDescription
        }
        saving = false
    }
}
