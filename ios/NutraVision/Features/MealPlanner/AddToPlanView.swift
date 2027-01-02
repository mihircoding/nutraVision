import NutraCore
import SwiftUI

/// Puts one dish in the plan, from anywhere in the app.
struct AddToPlanSheet: View {
    let dish: PlannableDish

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AddToPlanForm(dish: dish, day: Date(), meal: dish.meal ?? MealSlot.meal(at: Date())) { dismiss() }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// Day, meal and servings. `onAdded` closes the sheet it is in.
struct AddToPlanForm: View {
    let dish: PlannableDish
    let onAdded: () -> Void

    @Environment(AppModel.self) private var app
    @State private var day: Date
    @State private var meal: Meal
    @State private var servings = 1.0
    @State private var saving = false
    @State private var error: String?
    /// The same one on a retry, so a lost reply can't add it twice.
    @State private var entryId = UUID()

    init(dish: PlannableDish, day: Date, meal: Meal, onAdded: @escaping () -> Void) {
        self.dish = dish
        self.onAdded = onAdded
        _day = State(initialValue: day)
        _meal = State(initialValue: meal)
    }

    var body: some View {
        Form {
            Section {
                Text(dish.name).font(.headline)
                if let recipe = dish.recipe {
                    VerdictBadge(verdict: recipe.verdict(alone(recipe), conditionIds: app.profile?.conditions ?? []))
                    AvoidedFoodsNote(recipe: recipe)
                }
            }
            Section {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                Picker("Meal", selection: $meal) {
                    ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Stepper(value: $servings, in: 0.25...10, step: 0.25) { Text(PlanText.servings(servings)) }
            } footer: {
                if let kcal = dish.perServing?.kcal { Text("About \(Int((kcal * servings).rounded())) kcal") }
            }
            Section {
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                Button { Task { await add() } } label: {
                    Text(error == nil ? "Add to plan" : "Retry").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(saving)
            }
        }
        .navigationTitle("Add to plan")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { PlannerChoices.shared.open() }
    }

    /// Against the targets but not today's diary: it is for another day.
    private func alone(_ recipe: HomeRecipe) -> Verdict {
        HealthVerdict.evaluate(name: recipe.title, item: recipe.perServing.scaled(by: servings), targets: app.targets,
                               dailyGoalKcal: app.profile?.goalKcal(on: day) ?? app.targets.kcal, consumed: .zero, conditionIds: app.profile?.conditions ?? [],
                               mineralLimits: app.profile?.mineralLimits ?? .none)
    }

    private func add() async {
        guard let userId = Backend.shared.userId else { return }
        saving = true
        defer { saving = false }
        var entry = MealPlanEntry(dish: dish, userId: userId, day: DayKey.key(for: day), meal: meal, servings: servings)
        entry.id = entryId
        do {
            try await Backend.shared.insertMealPlan([entry])
            onAdded()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Says when a recipe has something the person chose to avoid.
struct AvoidedFoodsNote: View {
    let recipe: HomeRecipe

    var body: some View {
        let found = PlannerChoices.shared.avoid?.found(in: recipe) ?? []
        if !found.isEmpty {
            Label("Has \(found.joined(separator: ", ")), which you avoid", systemImage: "exclamationmark.triangle.fill")
                .font(.footnote).foregroundStyle(Theme.bad)
        }
    }
}

/// Changes the servings of a planned meal, and the name and calories of one that was typed in.
struct EditPlanEntryView: View {
    let entry: MealPlanEntry
    /// Set when it was marked as eaten but has no calories yet: saving then also logs it on this day.
    let logDate: Date?

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var servings: Double
    @State private var kcal: String
    @State private var saving = false
    @State private var error: String?

    init(entry: MealPlanEntry, logDate: Date?) {
        self.entry = entry
        self.logDate = logDate
        _name = State(initialValue: entry.name)
        _servings = State(initialValue: entry.servings)
        _kcal = State(initialValue: entry.perServing.map { String(Int($0.kcal.rounded())) } ?? "")
    }

    private var isTyped: Bool { entry.sourceRef == nil }
    private var isValid: Bool {
        !isTyped || (!trimmed.isEmpty && (logDate == nil ? NumberInput.isValidOptional(kcal, in: NumberInput.kcal)
            : (NumberInput.parse(kcal, in: NumberInput.kcal) ?? 0) > 0))
    }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isTyped {
                        TypedDishFields(name: $name, kcal: $kcal)
                    } else {
                        Text(entry.name)
                    }
                    Stepper(value: $servings, in: 0.25...50, step: 0.25) { Text(PlanText.servings(servings)) }
                } footer: {
                    if logDate != nil { Text("Add the calories of one serving to log it. Your best guess is fine.") }
                }
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            }
            .navigationTitle(logDate == nil ? "Edit" : "I ate this")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(logDate == nil ? "Save" : "Log") { Task { await save() } }.disabled(saving || !isValid)
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        var changed = entry
        changed.servings = servings
        if isTyped {
            changed.name = String(trimmed.prefix(200))
            changed.perServing = TypedDishFields.nutrients(kcal)
        }
        do {
            try await Backend.shared.updateMealPlan(changed)
            if let logDate { try await app.logPlanned(changed, on: logDate) }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Something that isn't a recipe, such as "Dinner at a friend's".
struct TypedDishFields: View {
    @Binding var name: String
    @Binding var kcal: String

    var body: some View {
        TextField("What is it?", text: $name)
        HStack {
            Text("Calories (optional)")
            Spacer()
            TextField("–", text: $kcal).keyboardType(.decimalPad).multilineTextAlignment(.trailing).numberFieldWidth(90)
                .accessibilityLabel("Calories per serving")
            Text("kcal").foregroundStyle(.secondary)
        }
    }

    static func nutrients(_ kcal: String) -> Nutrients? {
        NumberInput.parse(kcal, in: NumberInput.kcal).flatMap { $0 > 0 ? Nutrients(kcal: $0) : nil }
    }
}

/// Moves or copies a planned meal to another day or meal.
struct PlacePlanEntryView: View {
    let entry: MealPlanEntry
    let copying: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var day: Date
    @State private var meal: Meal
    @State private var copyId = UUID()
    @State private var saving = false
    @State private var error: String?

    init(entry: MealPlanEntry, date: Date, copying: Bool) {
        self.entry = entry
        self.copying = copying
        _day = State(initialValue: copying ? Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date : date)
        _meal = State(initialValue: entry.meal)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { Text(entry.name).font(.headline) }
                Section {
                    DatePicker("Day", selection: $day, displayedComponents: .date)
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            }
            .navigationTitle(copying ? "Copy to" : "Move to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(copying ? "Copy" : "Move") { Task { await save() } }.disabled(saving)
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        var placed = entry
        placed.day = DayKey.key(for: day)
        placed.meal = meal
        do {
            if copying {
                placed.id = copyId
                placed.eaten = false
                try await Backend.shared.insertMealPlan([placed])
            } else {
                try await Backend.shared.updateMealPlan(placed)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
