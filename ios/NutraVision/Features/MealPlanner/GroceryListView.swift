import NutraCore
import SwiftUI

/// What the rest of the week's recipes need, added up and sorted by aisle. Ticks, staples and own items stay on the phone.
struct GroceryListView: View {
    let model: MealPlanModel

    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault
    private let choices = PlannerChoices.shared
    @State private var newItem = ""

    private var week: String { model.week.keys[0] }

    /// Nil until loaded. The app's own recipes don't wait for it.
    private var meals: [SavedMealRow]? { FoodLibrary.shared.meals }
    @State private var loadError: String?
    @State private var retryTick = 0

    private var batches: [CookedBatch] {
        let meals = self.meals ?? []
        return GroceryList.batches(in: model.groceryFoods(own: meals), own: own(meals), from: model.firstOpenDay)
    }

    private func own(_ meals: [SavedMealRow]) -> [String: OwnDish] {
        Dictionary(meals.map { ($0.ref, $0.ownDish) }, uniquingKeysWith: { a, _ in a })
    }

    private func items(_ batches: [CookedBatch]) -> [GroceryItem] {
        GroceryList.items(for: batches, own: own(meals ?? []), pounds: unit == .lb)
    }

    /// Planned, but without a list of ingredients.
    private var notIncluded: [String] {
        let open = Set(model.week.keys[min(model.firstOpenDay, PlanWeek.length)...])
        var seen = Set<String>()
        return model.entries.filter { $0.recipe == nil && $0.ownDish(in: meals ?? []) == nil && !$0.eaten && open.contains($0.day) }.map(\.name)
            .filter { seen.insert($0).inserted }
    }

    /// Ingredients of own recipes that have no food or weight: "Salt, to taste".
    private func uncounted(_ batches: [CookedBatch]) -> [String] {
        let cooked = Set(batches.map(\.recipeId))
        var seen = Set<String>()
        return (meals ?? []).filter { cooked.contains($0.ref) }.flatMap { $0.notCounted ?? [] }.filter { seen.insert($0).inserted }
    }

    var body: some View {
        let batches = self.batches
        let all = items(batches)
        let uncounted = self.uncounted(batches)
        let needed = all.filter { !choices.isStaple($0) }
        let atHome = all.filter { choices.isStaple($0) }
        List {
            if let loadError {
                Section {
                    InlineError(message: "Your own recipes and saved meals aren't in this list. " + loadError) { retryTick += 1 }
                }
            } else if meals == nil {
                Section { ProgressView("Loading your own recipes").frame(maxWidth: .infinity) }
            }
            if all.isEmpty {
                Section { Text("Plan some recipes or saved meals for the coming days and their ingredients show up here.").foregroundStyle(.secondary) }
            }
            ForEach(Aisle.allCases) { aisle in
                let here = needed.filter { $0.aisle == aisle }
                if !here.isEmpty {
                    Section(aisle.title) { ForEach(here) { row($0) } }
                }
            }
            if !uncounted.isEmpty {
                Section("Also in your recipes") { ForEach(uncounted, id: \.self) { Text($0) } }
            }
            ownSection
            if !atHome.isEmpty {
                Section {
                    DisclosureGroup("At home (\(atHome.count))") {
                        ForEach(atHome) { item in
                            HStack {
                                Text(item.name)
                                Spacer()
                                Button("Buy") { choices.setStaple(item, false) }.buttonStyle(.borderless)
                                    .accessibilityLabel("Buy \(item.name)")
                            }
                        }
                    }
                }
            }
            if meals != nil, !notIncluded.isEmpty {
                Section("Not in this list") {
                    ForEach(notIncluded, id: \.self) { Text($0).foregroundStyle(.secondary) }
                }
            }
            Section {} footer: {
                Text("Hold an item you always have at home to skip it. Pack sizes are typical ones, so check how much the recipes use. Your ticks and own items are kept on this iPhone. " + FoodsToAvoid.note)
            }
        }
        .navigationTitle("Grocery list")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                ShareLink(item: shareText(needed, uncounted: uncounted)).disabled(needed.isEmpty && choices.ownItems.isEmpty)
            }
        }
        .onAppear { choices.open() }
        .task(id: retryTick) { await loadOwn() }
    }

    private func loadOwn() async {
        loadError = nil
        do {
            try await FoodLibrary.shared.loadMeals()
        } catch {
            // Those loaded earlier are good enough.
            if !Task.isCancelled, meals == nil { loadError = error.localizedDescription }
        }
    }

    private func shareText(_ needed: [GroceryItem], uncounted: [String]) -> String {
        GroceryList.text(title: "Grocery list", items: needed.filter { !choices.isTicked($0, week: week) },
                         own: uncounted + choices.ownItems.filter { !$0.bought }.map(\.name))
    }

    private func row(_ item: GroceryItem) -> some View {
        let ticked = choices.isTicked(item, week: week)
        return Button { choices.setTicked(item, !ticked, week: week) } label: {
            TickRow(title: item.name, detail: [item.buy, item.uses].compactMap { $0 }.joined(separator: " · "), ticked: ticked)
        }
        .contextMenu { Button("Always at home", systemImage: "house") { choices.setStaple(item, true) } }
        .swipeActions { Button("At home", systemImage: "house") { choices.setStaple(item, true) }.tint(Theme.accent2) }
        .accessibilityAddTraits(ticked ? .isSelected : [])
    }

    private var ownSection: some View {
        Section("My items") {
            ForEach(choices.ownItems) { item in
                Button {
                    if let i = choices.ownItems.firstIndex(where: { $0.id == item.id }) { choices.ownItems[i].bought.toggle() }
                } label: {
                    TickRow(title: item.name, detail: nil, ticked: item.bought)
                }
                .accessibilityAddTraits(item.bought ? .isSelected : [])
            }
            .onDelete { choices.ownItems.remove(atOffsets: $0) }
            HStack {
                TextField("Add an item", text: $newItem).submitLabel(.done).onSubmit(addOwn)
                Button("Add", action: addOwn).buttonStyle(.borderless)
                    .disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if choices.ownItems.contains(where: \.bought) {
                Button("Remove ticked items") { choices.ownItems.removeAll(where: \.bought) }
            }
        }
    }

    private func addOwn() {
        let name = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        choices.ownItems.append(.init(name: String(name.prefix(100))))
        newItem = ""
    }
}

private struct TickRow: View {
    let title: String
    let detail: String?
    let ticked: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: ticked ? "checkmark.circle.fill" : "circle").foregroundStyle(Theme.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).strikethrough(ticked).foregroundStyle(ticked ? Color.secondary : Color.primary)
                if let detail { Text(detail).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
