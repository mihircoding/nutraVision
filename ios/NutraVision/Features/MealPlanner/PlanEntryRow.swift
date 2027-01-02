import NutraCore
import SwiftUI

/// One planned meal, with what can be done with it.
struct PlanEntryRow: View {
    enum Action { case open, edit, move, copy, remove, log, unlog }

    let entry: MealPlanEntry
    let note: String?
    /// Not for days still to come.
    let canLog: Bool
    let busy: Bool
    let act: (Action) -> Void

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Button { act(.open) } label: { details }
                    .buttonStyle(.plain)
                    .disabled(entry.recipe == nil)
                if entry.eaten {
                    Label("In your diary", systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(Theme.accent2)
                } else if canLog {
                    Button("I ate this") { act(.log) }.buttonStyle(.bordered).controlSize(.small).tint(Theme.accent)
                        .disabled(busy)
                        .accessibilityLabel("I ate this: \(entry.name)")
                }
            }
            Spacer(minLength: 8)
            menu
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.meal.title).font(.caption).foregroundStyle(Theme.accent2)
            // A disabled button would grey out a name that only isn't a recipe.
            Text(entry.name).font(.headline).foregroundStyle(Color.primary)
            Text(facts).font(.footnote).foregroundStyle(.secondary)
            if let note { Label(note, systemImage: "takeoutbag.and.cup.and.straw").font(.footnote).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var facts: String {
        let amount = PlanText.servings(entry.servings)
        guard let n = entry.nutrition else { return amount + " · nutrition not known" }
        return amount + " · \(Int(n.kcal.rounded())) kcal"
    }

    private var menu: some View {
        Menu {
            if entry.eaten {
                Button("Take out of the diary", systemImage: "arrow.uturn.backward") { act(.unlog) }
            } else {
                Button("Edit", systemImage: "pencil") { act(.edit) }
                Button("Move", systemImage: "arrow.right") { act(.move) }
            }
            Button("Copy", systemImage: "doc.on.doc") { act(.copy) }
            Button("Remove from plan", systemImage: "trash", role: .destructive) { act(.remove) }
        } label: {
            Image(systemName: "ellipsis.circle").font(.title3).padding(6)
        }
        .disabled(busy)
        .accessibilityLabel("Options for \(entry.name)")
    }
}

enum PlanText {
    /// "1 serving", "1.5 servings"
    static func servings(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        return value == 1 ? "1 serving" : "\(number) servings"
    }
}

/// What a day's plan adds up to, and which of the person's limits it goes over.
struct PlanDayTotals: View {
    let entries: [MealPlanEntry]
    let date: Date

    @Environment(AppModel.self) private var app

    private var foods: [Nutrients] { entries.compactMap(\.nutrition) }
    private var targets: Targets {
        var targets = app.targets
        targets.kcal = app.profile?.goalKcal(on: date) ?? targets.kcal
        return targets
    }

    var body: some View {
        let total = foods.sum()
        NavigationLink {
            DayNutritionView(consumed: total, targets: targets, foods: foods,
                             limits: app.profile?.mineralLimits ?? .none, conditionIds: app.profile?.conditions ?? [])
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("Planned: \(Int(total.kcal.rounded())) of \(Int(targets.kcal.rounded())) kcal").font(.subheadline.weight(.semibold))
                ForEach(over(total), id: \.self) { Text($0).font(.footnote).foregroundStyle(Theme.bad) }
                let unknown = entries.count - foods.count
                if unknown > 0 {
                    Text(unknown == 1 ? "1 item has no nutrition, so this isn't the whole day." : "\(unknown) items have no nutrition, so this isn't the whole day.")
                        .font(.footnote).foregroundStyle(.secondary)
                } else if isTooLittle(total) {
                    Text("This is less than most people need in a day.").font(.footnote).foregroundStyle(Theme.moderation)
                }
            }
        }
        .accessibilityHint("Shows every nutrient")
    }

    private func over(_ total: Nutrients) -> [String] {
        guard let plan = app.profile?.intakePlan else { return [] }
        return TrendNutrient.allCases.filter { plan.aim($0) == .limit && plan.isMet($0, by: total) == false }.map { nutrient in
            "Over your \(nutrient.title.lowercased()) limit: \(nutrient.format(nutrient.value(in: total) ?? 0)) of \(nutrient.format(plan.target(nutrient) ?? 0))"
        }
    }

    /// Only once every main meal is planned: until then the day just isn't finished.
    private func isTooLittle(_ total: Nutrients) -> Bool {
        guard let plan = app.profile?.intakePlan else { return false }
        return Set(entries.map(\.meal)).isSuperset(of: [.breakfast, .lunch, .dinner]) && total.kcal < plan.minimumKcal
    }
}
