import NutraCore
import SwiftUI

struct ConditionDetailView: View {
    let condition: Condition

    @Environment(AppModel.self) private var app
    @State private var busy = false
    @State private var error: String?
    @State private var retry: (() -> Void)?
    @State private var started = false
    /// One id per screen visit, so a retry after a timeout updates the plan it may already have created
    /// instead of inserting a duplicate.
    @State private var planId = UUID()

    private var inConditions: Bool { app.profile?.conditions.contains(condition.id) ?? false }

    private var warnings: [String] {
        let age = app.profile.flatMap { TargetCalculator.age($0.bodyStats, now: Date()) }
        return ConditionCatalog.warnings(for: condition.id, profileConditions: app.profile?.conditions ?? [], isUnder18: age.map { $0 < 18 } ?? false)
    }

    var body: some View {
        List {
            Section {
                Label(condition.name, systemImage: condition.icon).font(.headline).foregroundStyle(Theme.accent)
                Text(condition.summary)
                ForEach(warnings, id: \.self) { warning in
                    Label(warning, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.bad)
                }
            }
            Section("Recommended") { ForEach(condition.recommend, id: \.self) { Text($0) } }
            Section("Avoid") { ForEach(condition.avoid, id: \.self) { Text($0) } }
            Section("Limits") {
                row("Macro split", "\(Int(condition.proteinPct))% protein / \(Int(condition.carbsPct))% carbs / \(Int(condition.fatPct))% fat")
                row("Sodium", "\(Int(condition.sodiumMg)) mg")
                row("Saturated fat", "up to \(Int(condition.satFatPctMax))% of calories")
                row("Fiber", "\(Int(condition.fiberG)) g")
            }
            Section("Sample day") {
                ForEach(condition.samplePlan.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(condition.samplePlan[i].meal.title).font(.subheadline.bold())
                        ForEach(condition.samplePlan[i].items.indices, id: \.self) { j in
                            let item = condition.samplePlan[i].items[j]
                            Text("\(item.name) · \(item.servingDesc)").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Section {
                if started { Text("Plan started. It is now your active plan.").foregroundStyle(Theme.accent) }
                if let error, let retry { InlineError(message: error, retry: retry) }
                Button("Start this plan") { startPlan() }
                    .buttonStyle(.borderedProminent).tint(Theme.accent).disabled(busy || started || app.profile == nil)
                Button(inConditions ? "In my conditions" : "Add to my conditions") { addCondition() }
                    .buttonStyle(.bordered).disabled(busy || inConditions || app.profile == nil)
            }
            ConditionRecipesSection(conditionId: condition.id)
            let recipes = ConditionCatalog.recipes(for: condition.id)
            if !recipes.isEmpty {
                Section {
                    ForEach(recipes) { RecipeRow(recipe: $0) }
                    Link("More recipes from the \(ConditionCatalog.recipePublisher)", destination: ConditionCatalog.recipeIndex)
                        .font(.subheadline)
                } header: {
                    Text("Recipe ideas")
                } footer: {
                    Text((ConditionCatalog.recipeNote(for: condition.id) ?? "")
                         + " Recipes by the \(ConditionCatalog.recipePublisher); tap one to open it.")
                }
            }
            Section {
                ForEach(ConditionCatalog.sources(for: condition.id), id: \.self) { SourceLink(source: $0) }
                SourceLink(source: ConditionCatalog.calorieMethod)
            } header: {
                Text("Sources")
            } footer: {
                Text("The limits and advice above follow these guidelines; the calorie target uses the Mifflin-St Jeor equation. NutraVision is not medical advice. Talk to your doctor before changing your diet or making medical decisions.")
            }
        }
        .navigationTitle(condition.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }

    private func startPlan() {
        guard let userId = Backend.shared.userId, let profile = app.profile else { return }
        var meals = condition.samplePlan
        for m in meals.indices {
            for i in meals[m].items.indices { meals[m].items[i].id = UUID() }
        }
        let plan = DietPlanRow(id: planId, userId: userId, authorId: userId, conditionId: condition.id,
                               name: "\(condition.name) plan", notes: nil, targets: profile.targets,
                               meals: meals, isActive: true)
        run(retrying: startPlan) {
            try await Backend.shared.saveDietPlan(plan)
            started = true
        }
    }

    private func addCondition() {
        guard let id = app.profile?.id else { return }
        run(retrying: addCondition) {
            // The server's copy: a save sends every column, and a stale one could undo limits or targets a doctor just set.
            var profile = try await Backend.shared.profile(id: id)
            if !profile.conditions.contains(condition.id) {
                profile.conditions = ConditionCatalog.toggling(condition.id, in: profile.conditions)
            }
            try await app.saveProfile(profile)  // targets recompute while automatic
        }
    }

    private func run(retrying: @escaping () -> Void, _ work: @escaping () async throws -> Void) {
        busy = true
        error = nil
        Task {
            defer { busy = false }
            do { try await work() } catch {
                self.error = error.localizedDescription
                retry = retrying
            }
        }
    }
}
