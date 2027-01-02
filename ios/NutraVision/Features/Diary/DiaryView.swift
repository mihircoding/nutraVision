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
    /// The chosen entries; nil when not choosing.
    @State private var selection: Set<UUID>?
    @State private var tool: Tool?
    @State private var confirmingDelete = false
    @State private var deleting = false

    private enum Tool: Identifiable {
        /// Nil copies a whole day.
        case copyFrom(Meal?)
        case move([FoodLogRow], copying: Bool)
        case save(SavedMealRow)

        var id: String {
            switch self {
            case .copyFrom(let meal): return "from-\(meal?.rawValue ?? "day")"
            case .move(_, let copying): return copying ? "copy" : "move"
            case .save(let meal): return meal.id.uuidString
            }
        }
    }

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
    private var goal: Double { AppModel.goalKcal(profile: subject ?? app.profile, day: day) }
    /// The day's own calorie goal in place of the target, which is the week's average.
    private var dayTargets: Targets {
        var out = targets
        out.kcal = goal
        return out
    }
    private var remaining: Double { goal - day.consumed.kcal }

    var body: some View {
        diary
            .toolbar {
                if !readOnly { ToolbarItem(placement: .primaryAction) { options } }
            }
            .safeAreaInset(edge: .bottom) { if selection != nil { selectionBar } }
            .sheet(item: $tool) { toolSheet($0) }
            .confirmationDialog("Delete \(foods(selected.count))?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deleteSelected() } }
            }
            .onChange(of: date) { selection = nil }
    }

    private var diary: some View {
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
                    DayNutritionView(consumed: day.consumed, targets: dayTargets, foods: day.logs.map(\.total),
                                     limits: mineralLimits, conditionIds: conditionIds, userId: userId, subject: subject, date: date)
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
            term(goal - AppModel.countedExerciseKcal(addExerciseKcal: addExercise, day: day), "Goal")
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
        let split = (subject ?? app.profile)?.goalSettings.mealSplit
        return Section {
            if let split {
                MealGoalLine(eaten: rows.map(\.total).sum(), goal: split.goal(for: meal, dayKcal: goal, dayCarbsG: targets.carbsG),
                             loaded: day.loaded, carbsIncomplete: rows.contains { $0.total.carbsLookMissing })
            }
            ForEach(rows) { entry($0) }
            if !readOnly, selection == nil {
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
                if !readOnly, selection == nil, day.loaded { mealMenu(meal, rows) }
            }
        }
    }

    private func mealMenu(_ meal: Meal, _ rows: [FoodLogRow]) -> some View {
        Menu {
            if !rows.isEmpty {
                Button("Save as a meal", systemImage: "square.and.arrow.down") { save(rows, named: meal) }
                Button("Copy to another day or meal", systemImage: "doc.on.doc") { tool = .move(rows, copying: true) }
                Button("Move to another day or meal", systemImage: "arrow.right") { tool = .move(rows, copying: false) }
            }
            Button("Copy from another day", systemImage: "calendar") { tool = .copyFrom(meal) }
        } label: {
            Image(systemName: "ellipsis.circle").font(.body).frame(minWidth: 32, minHeight: 32)
        }
        .accessibilityLabel("\(meal.title) options")
    }

    @ViewBuilder private func entry(_ row: FoodLogRow) -> some View {
        if readOnly {
            logRow(row)
        } else if let chosen = selection?.contains(row.id) {
            Button {
                if chosen { selection?.remove(row.id) } else { selection?.insert(row.id) }
            } label: {
                HStack {
                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(chosen ? Theme.accent2 : Color.secondary).accessibilityHidden(true)
                    logRow(row)
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(chosen ? .isSelected : [])
        } else {
            Button { editing = row } label: { logRow(row) }
                .buttonStyle(.plain)
                .swipeActions {
                    Button(role: .destructive) { Task { await delete(row) } } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { editing = row }
                    Button("Copy to another day or meal", systemImage: "doc.on.doc") { tool = .move([row], copying: true) }
                    Button("Move to another day or meal", systemImage: "arrow.right") { tool = .move([row], copying: false) }
                    Button("Select", systemImage: "checkmark.circle") { selection = [row.id] }
                }
        }
    }

    // MARK: Several entries

    private var selected: [FoodLogRow] { day.logs.filter { selection?.contains($0.id) == true } }

    private func foods(_ count: Int) -> String { count == 1 ? "1 food" : "\(count) foods" }

    @ViewBuilder private var options: some View {
        if selection != nil {
            Button("Done") { selection = nil }.disabled(deleting)
        } else {
            Menu {
                Button("Select foods", systemImage: "checkmark.circle") { selection = [] }.disabled(day.logs.isEmpty)
                Button("Copy a whole day", systemImage: "calendar") { tool = .copyFrom(nil) }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Diary options")
        }
    }

    private var selectionBar: some View {
        VStack(spacing: 8) {
            Text(selected.isEmpty ? "Tap the foods to choose" : "\(foods(selected.count)) chosen").font(.footnote)
            HStack {
                barButton("Copy", "doc.on.doc") { tool = .move(selected, copying: true) }
                barButton("Move", "arrow.right") { tool = .move(selected, copying: false) }
                barButton("Save meal", "square.and.arrow.down") { save(selected, named: selected.first?.meal ?? .snack) }
                barButton("Delete", "trash") { confirmingDelete = true }.tint(Theme.bad)
            }
            .disabled(selected.isEmpty || deleting)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func barButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).accessibilityHidden(true)
                Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    @ViewBuilder private func toolSheet(_ tool: Tool) -> some View {
        switch tool {
        case .copyFrom(let meal): CopyFromDayView(userId: userId, date: date, meal: meal) { await changed() }
        case .move(let rows, let copying): MoveFoodsView(rows: rows, copying: copying, day: date) { await changed() }
        case .save(let meal): SavedMealEditor(meal: meal, isNew: true) { selection = nil }
        }
    }

    /// Opens the editor with these foods; nothing is saved before its Save.
    private func save(_ rows: [FoodLogRow], named meal: Meal) {
        tool = .save(SavedMealRow(userId: userId, kind: .meal, name: "My \(meal.title.lowercased())", items: rows.map(SavedFood.init(log:))))
    }

    private func changed() async {
        selection = nil
        await reload()
    }

    private func deleteSelected() async {
        deleting = true
        defer { deleting = false }
        do {
            try await app.deleteLogs(selected)
            await changed()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func logRow(_ row: FoodLogRow) -> some View {
        // consumed = .zero: each food is judged on its own, for speed (colour only).
        let name = readOnly ? row.name : FoodLibrary.shared.verdictName(row.name, ref: row.sourceRef)
        let verdict = HealthVerdict.evaluate(name: name, item: row.total, targets: targets,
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
            // For the warnings about an own recipe's ingredients.
            if !readOnly, FoodLibrary.shared.meals == nil, day.logs.contains(where: { SavedMealRow.id(ofRef: $0.sourceRef) != nil }) {
                try? await FoodLibrary.shared.loadMeals()
            }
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
            try await app.addLogs(source.map { $0.copied(loggedAt: loggedAt) })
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
