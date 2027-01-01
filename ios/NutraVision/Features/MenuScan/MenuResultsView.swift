import NutraCore
import SwiftUI

/// The dishes of a scanned menu, best for this person first.
struct MenuResultsView: View {
    let result: MenuScanResult
    let scanId: UUID
    let meal: Meal
    let date: Date
    let onScanAgain: () -> Void
    let onLogged: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @State private var filter = MenuFilter()

    private var diner: MenuDiner { app.menuDiner(day: logDay) }

    var body: some View {
        let ranked = MenuRanking.rank(result.dishes, for: diner)
        let shown = filter.apply(to: ranked)
        List {
            Section {
                if !result.restaurant.isEmpty { Text(result.restaurant).font(.headline) }
                ForEach(MenuRanking.notes(for: diner), id: \.self) { note in
                    Label(note, systemImage: "exclamationmark.triangle").font(.footnote)
                }
                if result.moreDishes {
                    Label("This menu is longer than one scan can read, so some dishes are missing. Scan the other pages or sections separately.",
                          systemImage: "doc.on.doc").font(.footnote)
                }
                Text(leftToday).font(.footnote).foregroundStyle(.secondary)
            }
            filters(ranked)
            if shown.isEmpty {
                Text("No dishes match these filters.").foregroundStyle(.secondary)
            }
            group(.goodFit, in: shown)
            group(.moderation, in: shown)
            group(.notRecommended, in: shown)
            Button("Scan another menu", systemImage: "camera", action: onScanAgain)
        }
    }

    private var leftToday: String {
        guard let day = logDay ?? app.today, day.loaded else {
            return "Your diary for this day hasn't loaded, so dishes are compared with a full day's targets."
        }
        let kcal = Int(max(0, diner.dailyGoalKcal - diner.consumed.kcal).rounded())
        let sodium = Int(max(0, diner.targets.sodiumMg - diner.consumed.sodiumMg).rounded())
        return "Compared with what's left of this day's targets: \(kcal) kcal and \(sodium) mg sodium."
    }

    private func filters(_ ranked: [RankedDish]) -> some View {
        var seen = Set<String>()
        let sections = result.dishes.map(\.section).filter { !$0.isEmpty && seen.insert($0).inserted }
        let allergens = MenuAllergen.allCases.filter { allergen in ranked.contains { $0.dish.likelyContains(allergen) } }
        return Section {
            Picker("Show", selection: $filter.level) {
                Text("All dishes").tag(VerdictLevel?.none)
                ForEach([VerdictLevel.goodFit, .moderation, .notRecommended], id: \.self) { level in
                    Text(title(level, in: ranked)).tag(VerdictLevel?.some(level))
                }
            }
            if sections.count > 1 {
                Picker("Part of the menu", selection: $filter.section) {
                    Text("All").tag(String?.none)
                    ForEach(sections, id: \.self) { Text($0).tag(String?.some($0)) }
                }
            }
            if !allergens.isEmpty {
                Menu {
                    ForEach(allergens, id: \.self) { allergen in
                        Toggle(allergen.title.capitalized, isOn: hides(allergen))
                    }
                } label: {
                    LabeledContent("Hide likely", value: hidden)
                }
            }
        } footer: {
            if !filter.hiding.isEmpty { Text("Dishes still shown can contain these too. Ask the staff.") }
        }
    }

    private var hidden: String {
        let names = MenuAllergen.allCases.filter(filter.hiding.contains).map(\.title)
        return names.isEmpty ? "None" : names.joined(separator: ", ")
    }

    private func hides(_ allergen: MenuAllergen) -> Binding<Bool> {
        Binding(get: { filter.hiding.contains(allergen) },
                set: { if $0 { filter.hiding.insert(allergen) } else { filter.hiding.remove(allergen) } })
    }

    /// The dishes' own label: with celiac disease the middle group is "Ask the staff first", not "OK in moderation".
    private func title(_ level: VerdictLevel, in dishes: [RankedDish]) -> String {
        dishes.first { $0.fit.level == level }?.fit.label ?? level.rawValue
    }

    @ViewBuilder
    private func group(_ level: VerdictLevel, in dishes: [RankedDish]) -> some View {
        let members = dishes.filter { $0.fit.level == level }
        if !members.isEmpty {
            Section("\(title(level, in: members)) (\(members.count))") {
                ForEach(members) { item in
                    NavigationLink {
                        MenuDishView(dish: item.dish, restaurant: result.restaurant, scanId: scanId, meal: meal, date: date, onLogged: onLogged)
                    } label: {
                        row(item)
                    }
                }
            }
        }
    }

    private func row(_ item: RankedDish) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.dish.name).font(.subheadline.bold())
                Spacer()
                if !item.dish.price.isEmpty { Text(item.dish.price).font(.subheadline).foregroundStyle(.secondary) }
            }
            if item.dish.nutrients.kcal > 0 {
                Text("About \(Int(item.dish.nutrients.kcal.rounded())) kcal · \(Int(item.dish.nutrients.sodiumMg.rounded())) mg sodium")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let reason = item.fit.reasons.first {
                Label(reason.text, systemImage: "circle.fill").font(.footnote).foregroundStyle(item.fit.level.color)
            }
        }
    }
}
