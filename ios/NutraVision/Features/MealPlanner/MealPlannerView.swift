import NutraCore
import SwiftUI

/// A week of meals by day, with each day's total against the person's own targets. Show it inside a NavigationStack.
struct MealPlannerView: View {
    private enum Sheet: Identifiable {
        case add(day: Date, meal: Meal)
        case edit(MealPlanEntry, thenLog: Bool)
        case place(MealPlanEntry, copy: Bool)
        case fill

        var id: String {
            switch self {
            case .add(let day, let meal): return "add \(day) \(meal)"
            case .edit(let entry, _): return "edit \(entry.id)"
            case .place(let entry, let copy): return "place \(entry.id) \(copy)"
            case .fill: return "fill"
            }
        }
    }

    @Environment(AppModel.self) private var app
    @State private var model = MealPlanModel()
    @State private var sheet: Sheet?
    @State private var opened: HomeRecipe?
    @State private var showsEarlier = false

    /// So that this week opens at today.
    private var hidesEarlier: Bool { !showsEarlier && (model.todayIndex ?? 0) > 0 }

    var body: some View {
        List {
            weekSection
            if let error = model.error {
                Section { InlineError(message: error) { Task { await model.load() } } }
            }
            if model.loaded {
                let batches = CookedBatch.all(in: model.foods)
                if hidesEarlier {
                    Button("Show earlier days") { showsEarlier = true }
                }
                ForEach((hidesEarlier ? model.firstOpenDay : 0)..<PlanWeek.length, id: \.self) { day in
                    daySection(day, batches: batches)
                }
                Section {} footer: {
                    Text("Only you can see your plan. Your doctor sees what you log in the diary. " + RecipeLibrary.note)
                }
            } else if model.error == nil {
                Section { ProgressView("Loading your plan").frame(maxWidth: .infinity) }
            }
        }
        .navigationTitle("Meal planner")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $opened) { RecipeDetailView(recipe: $0) }
        .task(id: model.week) {
            PlannerChoices.shared.open()
            await model.load()
        }
        .refreshable { await model.load() }
        .sheet(item: $sheet, onDismiss: { Task { await model.load() } }) { sheetContent($0) }
    }

    @ViewBuilder private func sheetContent(_ sheet: Sheet) -> some View {
        switch sheet {
        case .add(let day, let meal): PlanPickerView(day: day, meal: meal)
        case .edit(let entry, let thenLog): EditPlanEntryView(entry: entry, logDate: thenLog ? date(of: entry) : nil)
        case .place(let entry, let copy): PlacePlanEntryView(entry: entry, date: date(of: entry), copying: copy)
        case .fill: PlanMyWeekView(model: model)
        }
    }

    private func date(of entry: MealPlanEntry) -> Date {
        model.week.keys.firstIndex(of: entry.day).map { model.week.days[$0] } ?? Date()
    }

    // MARK: The week

    private var weekSection: some View {
        Section {
            HStack {
                Button { model.show(model.week.moved(byWeeks: -1)) } label: { Image(systemName: "chevron.left").padding(8) }
                    .accessibilityLabel("Previous week")
                Spacer()
                Text(weekTitle).font(.headline).multilineTextAlignment(.center)
                Spacer()
                Button { model.show(model.week.moved(byWeeks: 1)) } label: { Image(systemName: "chevron.right").padding(8) }
                    .accessibilityLabel("Next week")
            }
            .buttonStyle(.borderless)
            if model.loaded {
                if model.firstOpenDay < PlanWeek.length {
                    Button { sheet = .fill } label: { Label("Plan my week", systemImage: "wand.and.stars") }
                }
                NavigationLink { GroceryListView(model: model) } label: { Label("Grocery list", systemImage: "cart") }
            }
        }
    }

    private var weekTitle: String {
        let days = model.week.days
        let range = (days[0]..<days[PlanWeek.length - 1]).formatted(.interval.month(.abbreviated).day())
        return model.todayIndex == nil ? range : "This week\n\(range)"
    }

    // MARK: A day

    private func daySection(_ day: Int, batches: [CookedBatch]) -> some View {
        let date = model.week.days[day]
        let entries = model.entries(on: day)
        return Section {
            ForEach(Meal.allCases, id: \.self) { meal in
                let planned = entries.filter { $0.meal == meal }
                ForEach(planned) { entry in
                    PlanEntryRow(entry: entry, note: cookingNote(entry, batches: batches), canLog: date <= Date(),
                                 busy: model.busy != nil) { act($0, on: entry, date: date) }
                }
                if planned.isEmpty {
                    Button { sheet = .add(day: date, meal: meal) } label: {
                        Label("Add \(meal == .snack ? "a snack" : meal.rawValue)", systemImage: "plus").font(.subheadline)
                    }
                }
            }
            if !entries.isEmpty { PlanDayTotals(entries: entries, date: date) }
        } header: {
            HStack {
                Text(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()) + (day == model.todayIndex ? " · Today" : ""))
                Spacer()
                Menu {
                    ForEach(Meal.allCases, id: \.self) { meal in
                        Button(meal.title) { sheet = .add(day: date, meal: meal) }
                    }
                } label: {
                    Image(systemName: "plus.circle")
                }
                .accessibilityLabel("Add to \(date.formatted(.dateTime.weekday(.wide)))")
            }
        }
    }

    /// "Cook 3 servings, for 2 meals" or "Leftovers from Monday".
    private func cookingNote(_ entry: MealPlanEntry, batches: [CookedBatch]) -> String? {
        guard let batch = batches.first(where: { $0.foodIds.contains(entry.id) }), batch.foodIds.count > 1 else { return nil }
        if batch.foodIds.first == entry.id { return "Cook \(batch.toCook) servings, for \(batch.foodIds.count) meals" }
        return "Leftovers from \(model.week.days[batch.day].formatted(.dateTime.weekday(.wide))). Keep them in the fridge."
    }

    private func act(_ action: PlanEntryRow.Action, on entry: MealPlanEntry, date: Date) {
        switch action {
        case .open: opened = entry.recipe
        case .edit: sheet = .edit(entry, thenLog: false)
        case .move: sheet = .place(entry, copy: false)
        case .copy: sheet = .place(entry, copy: true)
        case .remove: Task { await model.change(entry) { try await Backend.shared.deleteMealPlan(id: entry.id) } }
        case .log:
            // The diary needs calories, so ask for the ones that are missing.
            if entry.nutrition == nil {
                sheet = .edit(entry, thenLog: true)
                return
            }
            Task { await model.change(entry) { try await app.logPlanned(entry, on: date) } }
        case .unlog: Task { await model.change(entry) { try await app.unlogPlanned(entry) } }
        }
    }
}
