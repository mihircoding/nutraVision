import NutraCore
import SwiftUI

/// Splits the day's calories and carbs over the meals.
struct MealGoalsView: View {
    @Environment(AppModel.self) private var app
    @State private var kcal = MealGoalsView.parts(.even)
    @State private var carbs = MealGoalsView.parts(.even)
    @State private var sameForCarbs = true
    @State private var saving = false
    @State private var saved = false
    @State private var error: String?

    private static func parts(_ shares: MealShares) -> [Meal: Int] {
        Dictionary(uniqueKeysWithValues: Meal.allCases.map { ($0, shares[$0]) })
    }

    /// Nil while either doesn't add up to 100%.
    private var draft: MealSplit? {
        guard let forKcal = MealShares({ kcal[$0] ?? 0 }) else { return nil }
        if sameForCarbs { return MealSplit(kcal: forKcal, carbs: forKcal) }
        return MealShares({ carbs[$0] ?? 0 }).map { MealSplit(kcal: forKcal, carbs: $0) }
    }

    var body: some View {
        Form {
            if let profile = app.profile {
                if profile.backendHasGoalSettings {
                    editor(profile)
                } else {
                    Section { Text(Backend.noGoalSettings).foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("Goals per meal")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard let split = app.profile?.goalSettings.mealSplit else { return }
            kcal = Self.parts(split.kcal)
            carbs = Self.parts(split.carbs)
            sameForCarbs = split.kcal == split.carbs
        }
        .onChange(of: draft) { saved = false }
    }

    @ViewBuilder private func editor(_ profile: ProfileRow) -> some View {
        let today = profile.goalKcal(on: Date())
        let dayCarbs = profile.targets.carbsG
        part("Calories", $kcal) { TrendNutrient.calories.format(today * $0) }
        Section { Toggle("Split carbs the same way", isOn: $sameForCarbs) }
        if sameForCarbs {
            Section("Carbs") {
                ForEach(Meal.allCases, id: \.self) { meal in
                    LabeledContent(meal.title, value: TrendNutrient.carbs.format(dayCarbs * Double(kcal[meal] ?? 0) / 100))
                }
            }
        } else {
            part("Carbs", $carbs) { TrendNutrient.carbs.format(dayCarbs * $0) }
        }
        Section {
            if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            Button { Task { await save(draft) } } label: {
                if saving { ProgressView() } else if saved { Label("Saved", systemImage: "checkmark") } else { Text("Save") }
            }
            .disabled(saving || draft == nil || draft == profile.goalSettings.mealSplit)
            if profile.goalSettings.mealSplit != nil {
                Button("Remove meal goals") { Task { await save(nil) } }.disabled(saving)
            }
        } footer: {
            Text("The split starts with an example, not advice: with diabetes, ask your care team how many carbs to plan for each meal. "
                 + (profile.targetsSource == .doctor ? "Your daily goals stay as your doctor set them." : "Your daily goals don't change."))
        }
    }

    private func part(_ title: String, _ shares: Binding<[Meal: Int]>, amount: @escaping (Double) -> String) -> some View {
        let total = shares.wrappedValue.values.reduce(0, +)
        return Section {
            ForEach(Meal.allCases, id: \.self) { meal in
                let percent = shares.wrappedValue[meal] ?? 0
                let portion = amount(Double(percent) / 100)
                Stepper(value: Binding(get: { percent }, set: { shares.wrappedValue[meal] = $0 }), in: 0...100, step: 5) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meal.title)
                        Text("\(percent)% · \(portion)").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel("\(meal.title), \(title.lowercased())")
                .accessibilityValue("\(percent) percent, \(portion)")
            }
        } header: {
            Text(title)
        } footer: {
            if total != 100 {
                Text(total < 100 ? "\(100 - total)% still to give to a meal." : "\(total - 100)% too much. Together the meals make 100%.")
                    .foregroundStyle(Theme.bad)
            }
        }
    }

    private func save(_ split: MealSplit?) async {
        saving = true
        error = nil
        do {
            try await app.changeGoalSettings { $0.mealSplit = split }
            saved = split != nil
        } catch {
            self.error = error.localizedDescription
        }
        saving = false
    }
}
