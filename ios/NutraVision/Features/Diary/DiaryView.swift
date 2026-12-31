import Combine
import NutraCore
import SwiftUI

/// One day's food and exercise. Reused read-only by the doctor and opened on a given day by Progress.
/// Wrap in a NavigationStack (PatientTabs does).
struct DiaryView: View {
    let userId: UUID
    let readOnly: Bool
    /// A patient's profile when a doctor reads their diary: their targets, conditions and exercise setting apply.
    let subject: ProfileRow?

    @Environment(AppModel.self) private var app
    @State private var date: Date
    @State private var own: DayModel
    @State private var error: String?
    @State private var addTarget: AddTarget?
    @State private var editing: FoodLogRow?
    @State private var showExercise = false
    /// The meal being copied from the day before, while it runs.
    @State private var copying: Meal?

    private struct AddTarget: Identifiable {
        let meal: Meal
        var id: String { meal.rawValue }
    }

    init(userId: UUID, readOnly: Bool, date: Date = Date(), subject: ProfileRow? = nil) {
        self.userId = userId
        self.readOnly = readOnly
        self.subject = subject
        _date = State(initialValue: date)
        _own = State(initialValue: DayModel(userId: userId, date: date))
    }

    /// Today's shared model when it is the signed-in user's today, so edits elsewhere show here too.
    private var day: DayModel {
        if let t = app.today, t.userId == userId, Calendar.current.isDateInToday(date),
           Calendar.current.isDate(t.date, inSameDayAs: date) { return t }
        return own
    }

    private var targets: Targets { subject?.targets ?? app.targets }
    private var addExercise: Bool { (subject ?? app.profile)?.addExerciseKcal == true }
    private var conditionIds: [String] { (subject ?? app.profile)?.conditions ?? [] }
    private var mineralLimits: MineralLimits { (subject ?? app.profile)?.mineralLimits ?? .none }
    /// With diabetes, carbs are planned meal by meal.
    private var countsCarbs: Bool { conditionIds.contains("t1_diabetes") || conditionIds.contains("t2_diabetes") }
    private var goal: Double { AppModel.goalKcal(targets: targets, addExerciseKcal: addExercise, day: day) }
    private var remaining: Double { goal - day.consumed.kcal }

    var body: some View {
        List {
            if let error {
                Section {
                    Text(error).font(.footnote).foregroundStyle(Theme.bad)
                    Button("Retry") { Task { await reload() } }.buttonStyle(.bordered)
                }
            }
            Section {
                dateStepper
                equation
                NavigationLink("Nutrition") { 
                    DayNutritionView(consumed: day.consumed, targets: targets, foods: day.logs.map(\.total),
                                     limits: mineralLimits, conditionIds: conditionIds)
                }.disabled(!day.loaded)
            } footer: {
                if readOnly { Text("Days follow this phone's time zone, which may differ from the patient's.") }
            }
            ForEach(Meal.allCases, id: \.self) { meal in mealSection(meal) }
            Section("Exercise") {
                if day.workouts.isEmpty {
                    EmptyNote("No exercise logged", loaded: day.loaded, failed: error != nil)
                }
                ForEach(day.workouts) { w in
                    HStack {
                        Label(w.kind.title, systemImage: w.kind.symbol)
                        if w.source == .healthkit { HealthHeart() }
                        Spacer()
                        Text("\(Int(w.durationMin.rounded())) min · \(Int(w.kcal.rounded())) kcal")
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions {
                        if !readOnly {
                            Button(role: .destructive) { Task { await delete(w) } } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                if !readOnly {
                    Button("Add exercise") { showExercise = true }
                }
            }
        }
        .navigationTitle(subject?.displayName ?? "Diary")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: date) { await reload() }
        // Left open past midnight: follow today, or breakfast would be logged to yesterday.
        .onChange(of: app.today?.date) { old, new in
            if !readOnly, let old, let new, Calendar.current.isDate(date, inSameDayAs: old) { date = new }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            if readOnly, Calendar.current.isDateInYesterday(date) { date = Date() }  // a doctor has no `app.today`
        }
        .refreshable { await reload() }
        .sheet(item: $addTarget, onDismiss: { Task { await reload() } }) { target in
            AddFoodView(meal: target.meal, date: date)
                .environment(\.logDay, Calendar.current.isDateInToday(date) ? nil : day)
        }
        .sheet(isPresented: $showExercise) {
            LogExerciseView(date: date) { await reload() }
        }
        .sheet(item: $editing) { row in
            EditLogSheet(row: row) { await reload() }
        }
    }

    // MARK: Header

    private var dateStepper: some View {
        HStack {
            Button { move(-1) } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Previous day")
            Spacer()
            Text(Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.weekday().month().day()))
                .font(.headline)
            Spacer()
            Button { move(1) } label: { Image(systemName: "chevron.right") }.accessibilityLabel("Next day")
        }
        .buttonStyle(.borderless)
    }

    private var equation: some View {
        HStack {
            term(targets.kcal, "Goal")
            Text("−")
            term(day.loaded ? day.consumed.kcal : nil, "Food")
            Text("+")
            term(day.loaded ? AppModel.countedExerciseKcal(addExerciseKcal: addExercise, day: day) : nil, "Exercise")
            Text("=")
            term(day.loaded ? remaining : nil, "Remaining", color: remaining < 0 ? Theme.bad : Theme.accent)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func term(_ value: Double?, _ label: String, color: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(value.map { "\(Int($0.rounded()))" } ?? "–").font(.headline).foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Meals

    private func mealSection(_ meal: Meal) -> some View {
        let rows = day.logs.filter { $0.meal == meal }
        let kcal = rows.reduce(0) { $0 + $1.total.kcal }
        let carbs = rows.reduce(0) { $0 + $1.total.carbsG }
        return Section {
            ForEach(rows) { row in
                Button { if !readOnly { editing = row } } label: { logRow(row) }
                    .buttonStyle(.plain)
                    .swipeActions {
                        if !readOnly {
                            Button(role: .destructive) { Task { await delete(row) } } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
            }
            if !readOnly {
                Button("Add Food") { addTarget = AddTarget(meal: meal) }
                if day.loaded && rows.isEmpty {
                    Button {
                        Task { await copyFromPreviousDay(meal) }
                    } label: {
                        Label("Copy from \(previousDayName)", systemImage: "doc.on.doc")
                    }
                    .disabled(copying != nil)
                }
            }
        } header: {
            HStack {
                Text(meal.title)
                Spacer()
                Text(!day.loaded ? "–" : countsCarbs && !rows.isEmpty
                     ? "\(rows.contains { $0.total.carbsLookMissing } ? "carbs incomplete" : "\(Int(carbs.rounded())) g carbs") · \(Int(kcal.rounded())) kcal" : "\(Int(kcal.rounded())) kcal")
            }
        }
    }

    private func logRow(_ row: FoodLogRow) -> some View {
        // consumed = .zero: each food is judged on its own, for speed (colour only).
        let verdict = HealthVerdict.evaluate(name: row.name, item: row.total, targets: targets,
                                             dailyGoalKcal: goal, consumed: .zero,
                                             conditionIds: conditionIds, mineralLimits: mineralLimits)
        return HStack {
            Circle().fill(verdict.level.color).frame(width: 10, height: 10).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name)
                Text(row.servings == 1 ? row.servingDesc
                     : "\(row.servingDesc) × \(row.servings.formatted(.number.precision(.fractionLength(0...2))))")
                    .font(.footnote).foregroundStyle(.secondary)
                // Say why a food is flagged; the dot alone left patients and doctors guessing.
                if verdict.level != .goodFit, let reason = verdict.reasons.first {
                    Text(reason.text).font(.caption).foregroundStyle(verdict.level.color)
                }
            }
            Spacer()
            Text("\(Int(row.total.kcal.rounded()))").foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(verdict.level.rawValue)
    }

    // MARK: Actions

    private func move(_ days: Int) {
        date = Calendar.current.date(byAdding: .day, value: days, to: date) ?? date
    }

    private func reload() async {
        if !Calendar.current.isDate(own.date, inSameDayAs: date) {
            own.logs = []  // never show another day's food under this date, not even while loading
            own.workouts = []
            own.loaded = false
        }
        own.date = date
        do {
            try await day.load()
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }

    private func delete(_ row: FoodLogRow) async {
        do {
            try await Backend.shared.deleteFoodLog(id: row.id)
            await HealthSync.shared.remove(row.id)
            await reload()
            if userId == Backend.shared.userId { await app.refresh() }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var previousDayName: String {
        Calendar.current.isDateInToday(date) ? "yesterday" : "the day before"
    }

    /// Logs the same foods as the day before's `meal` on this day: most people eat the same breakfast often.
    private func copyFromPreviousDay(_ meal: Meal) async {
        guard let previous = Calendar.current.date(byAdding: .day, value: -1, to: date) else { return }
        // Both now: the user can move to another day while the foods load, and they belong to this one.
        let loggedAt = FoodLogRow.loggedAt(for: date)
        let sourceName = previousDayName
        copying = meal
        defer { copying = nil }
        do {
            let source = try await Backend.shared.foodLogs(userId: userId, day: previous).filter { $0.meal == meal }
            guard !source.isEmpty else {
                error = "Nothing was logged for \(meal.title.lowercased()) \(sourceName)."
                return
            }
            let copies = source.map { row in
                var copy = row
                copy.id = UUID()
                copy.loggedAt = loggedAt
                copy.scanId = nil
                return copy
            }
            try await app.addLogs(copies)
            await reload()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Removes a workout. One imported from Apple Health stays deleted: imports only pick up new ones.
    private func delete(_ workout: WorkoutRow) async {
        do {
            try await Backend.shared.deleteWorkout(id: workout.id)
            await reload()
            if userId == Backend.shared.userId { await app.refresh() }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Change the amount and meal of one logged food.
private struct EditLogSheet: View {
    let row: FoodLogRow
    let onSaved: () async -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var servings: Double
    /// The amount in grams, for foods whose serving has a weight: 10 g of butter can't be reached in quarter servings.
    @State private var gramsText: String
    @State private var meal: Meal
    @State private var error: String?
    @State private var saving = false

    init(row: FoodLogRow, onSaved: @escaping () async -> Void) {
        self.row = row
        self.onSaved = onSaved
        _servings = State(initialValue: row.servings)
        _gramsText = State(initialValue: Self.gramsText(row, servings: row.servings))
        _meal = State(initialValue: row.meal)
    }

    private static func servingGrams(_ row: FoodLogRow) -> Double? { row.servingGrams.flatMap { $0 > 0 ? $0 : nil } }

    private static func gramsText(_ row: FoodLogRow, servings: Double) -> String {
        guard let each = servingGrams(row) else { return "" }
        return (each * servings).formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
    }

    private static func grams(_ text: String) -> Double? {
        NumberInput.parse(text, in: NumberInput.grams).flatMap { $0 > 0 ? $0 : nil }
    }

    private var measure: String { AmountUnit.of(servingDesc: row.servingDesc) }

    private var amountValid: Bool { Self.servingGrams(row) == nil || Self.grams(gramsText) != nil }

    private var steppedServings: Binding<Double> {
        Binding(get: { servings }, set: {
            servings = $0
            gramsText = Self.gramsText(row, servings: $0)
        })
    }

    private var typedGrams: Binding<String> {
        Binding(get: { gramsText }, set: {
            guard $0 != gramsText else { return }
            gramsText = $0
            if let each = Self.servingGrams(row), let grams = Self.grams($0) { servings = grams / each }
        })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(row.name) {
                    Stepper(value: steppedServings, in: min(0.25, row.servings)...max(50, row.servings), step: 0.25) {
                        Text("Servings: \(servings.formatted(.number.precision(.fractionLength(0...2))))")
                    }
                    if Self.servingGrams(row) != nil {
                        HStack {
                            Text("Amount")
                            Spacer()
                            TextField(measure, text: typedGrams)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                                .accessibilityLabel(measure == "ml" ? "Amount in milliliters" : "Amount in grams")
                            Text(measure).foregroundStyle(.secondary)
                        }
                    }
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    Text("\(Int(row.perServing.scaled(by: servings).kcal.rounded())) kcal").foregroundStyle(.secondary)
                }
                if let error {
                    Section {
                        Text(error).font(.footnote).foregroundStyle(Theme.bad)
                        Button("Retry") { save() }.buttonStyle(.bordered)
                    }
                }
            }
            .navigationTitle("Edit entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving || !amountValid) }
            }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        var updated = row
        updated.servings = servings
        updated.meal = meal
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                try await Backend.shared.updateFoodLog(updated)
                await HealthSync.shared.remove(updated.id)  // Health has no update: replace the entry
                await HealthSync.shared.save(updated)
                await onSaved()
                if row.userId == Backend.shared.userId { await app.refresh() }
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
