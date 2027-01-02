import Accessibility
import NutraCore
import SwiftUI

/// Saved meals and own recipes as a screen of its own. Push it, or wrap it in a NavigationStack.
struct SavedMealsView: View {
    var body: some View {
        SavedMealsList(meal: MealSlot.meal(at: Date()), date: Date())
            .navigationTitle("My meals & recipes")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// The list itself, also used in Add food. Logs to `meal` on `date`, or reports the choice when `onPick` is set.
struct SavedMealsList: View {
    let meal: Meal
    let date: Date
    var search = ""
    /// Called after a meal was added from its own screen.
    var onLogged: (() -> Void)?
    /// Called after one was added with its + button.
    var onQuickAdd: (() -> Void)?
    var onPick: ((SavedFood) -> Void)?

    @Environment(AppModel.self) private var app
    @State private var loadError: String?
    @State private var actionError: String?
    @State private var retryTick = 0
    @State private var creating: SavedMealRow?
    @State private var importing = false
    @State private var deleting: SavedMealRow?
    @State private var adding: UUID?
    @State private var added: Set<UUID> = []

    private var library: FoodLibrary { .shared }

    var body: some View {
        let meals = library.meals
        return List {
            if let loadError { InlineError(message: loadError) { retryTick += 1 } }
            if meals == nil, loadError == nil { ProgressView().frame(maxWidth: .infinity) }
            section("My recipes", .recipe, of: meals, empty: "Build a recipe from its ingredients once, then log it by the serving.")
            section("Saved meals", .meal, of: meals, empty: "Save foods you often eat together, here or from a meal in your diary.")
        }
        .task(id: retryTick) { await load() }
        .refreshable { await load() }
        .sheet(item: $creating) { SavedMealEditor(meal: $0, isNew: true) }
        .sheet(isPresented: $importing) { RecipeImportView() }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: isDeleting, titleVisibility: .visible, presenting: deleting) { row in
            Button("Delete", role: .destructive) { delete(row) }
        } message: { _ in
            Text("What you already logged stays in your diary.")
        }
        .alert("That didn't work", isPresented: hasActionError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(actionError ?? "")
        }
    }

    private var isDeleting: Binding<Bool> { Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }) }
    private var hasActionError: Binding<Bool> { Binding(get: { actionError != nil }, set: { if !$0 { actionError = nil } }) }

    private func section(_ title: String, _ kind: SavedMealRow.Kind, of meals: [SavedMealRow]?, empty: String) -> some View {
        let rows = (meals ?? []).filter {
            $0.kind == kind && (search.isEmpty || $0.verdictName.localizedCaseInsensitiveContains(search))
        }
        return Section(title) {
            if meals != nil, rows.isEmpty {
                Text(search.isEmpty ? empty : "No match.").foregroundStyle(.secondary)
            }
            ForEach(rows) { row in
                NavigationLink { destination(row) } label: { label(row) }
                    .swipeActions {
                        if onPick == nil {
                            Button("Delete", systemImage: "trash") { deleting = row }.tint(Theme.bad)
                        }
                    }
            }
            if onPick == nil, meals != nil {
                Button(kind == .recipe ? "New recipe" : "New meal", systemImage: "plus") { create(kind) }
                if kind == .recipe { Button("Import a recipe", systemImage: "square.and.arrow.down") { importing = true } }
            }
        }
    }

    @ViewBuilder private func destination(_ row: SavedMealRow) -> some View {
        if let onPick {
            FoodDetailView(item: row.item, meal: meal, date: date, source: .manual, onLogged: onLogged,
                           onPick: { onPick(SavedFood(item: $0, servings: $1, source: .manual)) })
        } else {
            SavedMealDetailView(saved: row, meal: meal, date: date, onLogged: onLogged)
        }
    }

    private func label(_ row: SavedMealRow) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                Text(row.subtitle).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            if onPick == nil {
                QuickAddButton(name: row.name, state: added.contains(row.id) ? .added : adding == row.id ? .adding : .ready) { add(row) }
                    .disabled(adding != nil)
            }
        }
    }

    // MARK: Actions

    private func load() async {
        loadError = nil
        do {
            try await library.loadMeals()
        } catch {
            if !Task.isCancelled { loadError = error.localizedDescription }
        }
    }

    private func create(_ kind: SavedMealRow.Kind) {
        guard let userId = Backend.shared.userId else { return }
        creating = SavedMealRow(userId: userId, kind: kind, name: "", items: [])
    }

    private func add(_ row: SavedMealRow) {
        adding = row.id
        Task {
            defer { adding = nil }
            do {
                try await app.addLogs(row.logRows(portion: 1, date: date, meal: meal))
                added.insert(row.id)
                onQuickAdd?()
                AccessibilityNotification.Announcement("Added \(row.name) to \(meal.title)").post()
            } catch {
                actionError = error.localizedDescription
            }
        }
    }

    private func delete(_ row: SavedMealRow) {
        Task {
            do { try await library.delete(row) } catch { actionError = error.localizedDescription }
        }
    }
}

extension SavedMealRow {
    /// "3 foods · 540 kcal", or for a recipe "Makes 4 · 320 kcal per serving".
    var subtitle: String {
        let kcal = Int(perServing.kcal.rounded())
        switch kind {
        case .meal: return "\(items.count == 1 ? "1 food" : "\(items.count) foods") · \(kcal) kcal"
        case .recipe:
            let left = notCounted?.count ?? 0
            return "Makes \(servings.formatted(.number.precision(.fractionLength(0...2)))) · \(kcal) kcal per serving"
                + (left == 0 ? "" : " · \(left) not counted")
        }
    }
}

/// Logs a food at once, with the portion its row shows. Afterwards it's a check mark, so a second tap can't add it twice.
struct QuickAddButton: View {
    enum Progress { case ready, adding, added }

    let name: String
    let state: Progress
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if state == .adding {
                ProgressView()
            } else {
                Image(systemName: state == .added ? "checkmark.circle.fill" : "plus.circle.fill").font(.title2)
            }
        }
        .buttonStyle(.borderless)  // or a tap anywhere in the row would press it
        .tint(Theme.accent2)
        .frame(minWidth: 44, minHeight: 44)
        .disabled(state != .ready)
        .accessibilityLabel(state == .added ? "Added \(name)" : "Add \(name)")
    }
}
