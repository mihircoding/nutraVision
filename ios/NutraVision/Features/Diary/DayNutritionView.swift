import NutraCore
import SwiftUI

/// Each nutrient for one day against its target.
struct DayNutritionView: View {
    let consumed: Nutrients
    let targets: Targets
    /// Each food of the day, to say how many don't list potassium or phosphorus.
    let foods: [Nutrients]
    let limits: MineralLimits
    let conditionIds: [String]
    /// Whose diary the foods come from; nil for a plan, which isn't in the diary yet.
    var userId: UUID?
    /// A patient's profile when a doctor reads their diary.
    var subject: ProfileRow?
    var date = Date()
    @AppStorage(MacroDisplay.netCarbsKey) private var netCarbs = false

    private var rows: [(name: String, value: Double, target: Double, unit: String, isLimit: Bool)] {
        [("Calories", consumed.kcal, targets.kcal, "kcal", false),
         ("Protein", consumed.proteinG, targets.proteinG, "g", false),
         netCarbs ? ("Net carbs", consumed.netCarbsG, max(targets.carbsG - targets.fiberG, 0), "g", false)
            : ("Carbs", consumed.carbsG, targets.carbsG, "g", false),
         ("Fat", consumed.fatG, targets.fatG, "g", false),
         ("Saturated fat", consumed.satFatG, targets.satFatG, "g", true),
         ("Sodium", consumed.sodiumMg, targets.sodiumMg, "mg", true),
         ("Fiber", consumed.fiberG, targets.fiberG, "g", false)]
    }

    var body: some View {
        List {
            ForEach(rows, id: \.name) { row in
                let fraction = row.target > 0 ? row.value / row.target : 0
                let over = row.isLimit && fraction > 1
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(row.name)
                        Spacer()
                        amount("\(Int(row.value.rounded())) / \(Int(row.target.rounded())) \(row.unit)", over: over)
                    }
                    ProgressView(value: min(fraction, 1))
                        .tint(over ? Theme.bad : Theme.accent).accessibilityHidden(true)
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
            Section { LabeledContent("Sugar", value: "\(Int(consumed.sugarG.rounded())) g") }
            if let userId {
                Section("Which foods it came from") {
                    let counted = limits.counted(conditionIds: conditionIds).compactMap { TrendNutrient(rawValue: $0.rawValue) }
                    ForEach([.protein, .carbs, .fat, .satFat, .sodium, .fiber, .sugar] + counted) { nutrient in
                        NavigationLink(nutrient.title) {
                            NutrientDetailView(nutrient: nutrient, userId: userId, subject: subject, date: date)
                        }
                    }
                }
            }
            let counted = limits.counted(conditionIds: conditionIds)
            if !counted.isEmpty {
                Section {
                    ForEach(counted, id: \.self) { mineral($0) }
                } header: {
                    Text("Kidney diet")
                } footer: {
                    Text("Many labels don't list these, so the real amount can be higher. Limits come from your care team: enter them in More > Profile & Goals.")
                }
            }
        }
        .navigationTitle("Nutrition")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The sign says it too, for anyone who can't tell the colours apart.
    private func amount(_ text: String, over: Bool) -> some View {
        HStack(spacing: 4) {
            if over { Image(systemName: "exclamationmark.triangle.fill").font(.caption).accessibilityLabel("Over the limit") }
            Text(text)
        }
        .foregroundStyle(over ? Theme.bad : Color.secondary)
    }

    private func mineral(_ mineral: Mineral) -> some View {
        let intake = MineralIntake(mineral, in: foods)
        let limit = limits[mineral]
        let over = limit.map { intake.knownMg > $0 } ?? false
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(mineral.title)
                Spacer()
                amount("\(Int(intake.knownMg.rounded()))\(limit.map { " / \(Int($0.rounded()))" } ?? "") mg", over: over)
            }
            if let limit { ProgressView(value: min(intake.knownMg, limit), total: limit).tint(over ? Theme.bad : Theme.accent).accessibilityHidden(true) }
            if let note = intake.note { Text(note).font(.caption).foregroundStyle(Theme.moderation) }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
