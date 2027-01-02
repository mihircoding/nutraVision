import NutraCore
import SwiftUI

/// Fills the empty meals of a week on the phone. Nothing is saved until the person likes what they see.
struct PlanMyWeekView: View {
    private struct Proposal {
        let result: WeekPlanner.Result
        /// Made once, so that saving again after a lost reply can't add them twice.
        let entries: [MealPlanEntry]
    }

    let model: MealPlanModel

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    private let choices = PlannerChoices.shared
    @State private var meals = Set(Meal.allCases)
    @State private var proposal: Proposal?
    @State private var working = false
    @State private var error: String?

    private var plan: IntakePlan {
        app.profile?.intakePlan ?? IntakePlan(targets: app.targets, sex: .unspecified)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let proposal { preview(proposal) } else { options }
            }
            .navigationTitle("Plan my week")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if proposal == nil { Button("Cancel") { dismiss() } } else { Button("Back") { proposal = nil } }
                }
            }
        }
    }

    // MARK: What to fill it with

    private var options: some View {
        let planner = WeekPlanner(plan: plan, styles: choices.styles, avoid: choices.avoid ?? FoodsToAvoid())
        return Form {
            avoidSection
            Section {
                ForEach(RecipeStyle.allCases) { style in
                    Toggle(style.title, isOn: Binding(get: { choices.styles.contains(style) },
                                                         set: { choices.styles.set(style, $0) }))
                }
            } header: {
                Text("Ways of eating")
            } footer: {
                Text("A recipe must fit every one you turn on.")
            }
            Section("Meals to fill") {
                ForEach(Meal.allCases, id: \.self) { meal in
                    Toggle(meal.title, isOn: Binding(get: { meals.contains(meal) }, set: { meals.set(meal, $0) }))
                }
            }
            Section {
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                Button { Task { await propose() } } label: {
                    Text(working ? "Planning…" : "Make a plan").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(working || choices.avoid == nil || meals.isEmpty || planner.recipes.isEmpty)
            } footer: {
                Text(fitNote(planner))
            }
        }
    }

    private var avoidSection: some View {
        Section {
            NavigationLink { AvoidFoodsView() } label: {
                LabeledContent("Foods to avoid", value: choices.avoid?.summary ?? "Choose")
            }
            if choices.avoid == nil {
                Button("I have nothing to avoid") { choices.avoid = FoodsToAvoid() }
            }
        } header: {
            Text("Allergies and dislikes")
        } footer: {
            Text(FoodsToAvoid.note)
        }
    }

    private func fitNote(_ planner: WeekPlanner) -> String {
        let names = plan.conditions.filter { $0 != "general" }.map { ConditionCatalog.condition(id: $0).name }
        let count = planner.recipes.count
        let fit = count == 0 ? "No recipes fit everything you chose." : count == 1 ? "1 recipe fits everything you chose." : "\(count) recipes fit everything you chose."
        let who = names.isEmpty ? "" : " Only recipes that suit all your conditions are used: \(names.formatted(.list(type: .and)))."
        return fit + who + " Only empty meals are filled, near your calorie target and under your limits."
    }

    private func propose() async {
        guard let userId = Backend.shared.userId else { return }
        working = true
        defer { working = false }
        error = nil
        var days = model.daysToFill(meals, today: app.today)
        for i in days.indices { days[i].goalKcal = app.profile?.goalKcal(on: model.week.days[days[i].index]) }
        guard days.contains(where: { !$0.open.isEmpty }) else {
            error = "There are no empty meals left to fill this week."
            return
        }
        let plan = self.plan, styles = choices.styles, avoid = choices.avoid ?? FoodsToAvoid(), foods = model.foods
        let seed = UInt64.random(in: .min ... .max)
        // Off the main thread: it can take a moment on an older phone.
        let result = await Task.detached(priority: .userInitiated) {
            WeekPlanner(plan: plan, styles: styles, avoid: avoid).fill(days, planned: foods, seed: seed)
        }.value
        proposal = Proposal(result: result, entries: result.picks.map {
            MealPlanEntry(dish: PlannableDish($0.recipe), userId: userId, day: model.week.keys[$0.day], meal: $0.meal, servings: $0.servings)
        })
    }

    // MARK: The proposal

    private func preview(_ proposal: Proposal) -> some View {
        List {
            if !proposal.result.notes.isEmpty {
                Section {
                    ForEach(proposal.result.notes, id: \.self) { Label($0, systemImage: "info.circle").font(.footnote) }
                }
            }
            Section {
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                if !proposal.entries.isEmpty {
                    Button { Task { await use(proposal) } } label: {
                        Text(error == nil ? "Use this plan" : "Retry").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                }
                Button("Try another") { Task { await propose() } }.frame(maxWidth: .infinity)
            }
            .disabled(working)
            ForEach(0..<PlanWeek.length, id: \.self) { day in
                let picks = proposal.result.picks.filter { $0.day == day }
                let gaps = proposal.result.gaps.filter { $0.day == day }
                if !picks.isEmpty || !gaps.isEmpty {
                    Section {
                        ForEach(picks, id: \.meal) { row($0) }
                        ForEach(gaps, id: \.meal) { Text("\($0.meal.title): left empty").foregroundStyle(.secondary) }
                    } header: {
                        Text(model.week.days[day].formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    } footer: {
                        Text("\(Int(total(picks).rounded())) kcal in these meals")
                    }
                }
            }
            Section {} footer: { Text(FoodsToAvoid.note + " Plans are made from estimates and are not medical advice.") }
        }
    }

    private func total(_ picks: [WeekPlanner.Pick]) -> Double {
        picks.reduce(0) { $0 + $1.recipe.perServing.kcal * $1.servings }
    }

    private func row(_ pick: WeekPlanner.Pick) -> some View {
        NavigationLink { RecipeDetailView(recipe: pick.recipe) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(pick.meal.title).font(.caption).foregroundStyle(Theme.accent2)
                Text(pick.recipe.title)
                Text("\(PlanText.servings(pick.servings)) · \(Int((pick.recipe.perServing.kcal * pick.servings).rounded())) kcal")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func use(_ proposal: Proposal) async {
        working = true
        defer { working = false }
        do {
            try await Backend.shared.insertMealPlan(proposal.entries)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
