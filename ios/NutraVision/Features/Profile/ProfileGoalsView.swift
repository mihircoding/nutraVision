import NutraCore
import SwiftUI

private let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    f.isLenient = true  // where clocks change at midnight, a day can lack 00:00, and a strict formatter returns nil
    return f
}()

extension ProfileRow {
    /// Targets follow the body, conditions and pace while they are automatic.
    mutating func recomputeTargets() {
        guard targetsSource == .auto else { return }
        let fresh = TargetCalculator.targets(stats: bodyStats, conditionIds: conditions, weeklyRateKg: weeklyRateKg)
        if fresh != targets { targets = fresh }
    }

    /// Height and weight are filled in and could belong to a person.
    var hasUsableBody: Bool { heightCm != nil && weightKg != nil && bodyWarning == nil && goalWarning == nil }

    /// A number that is almost certainly a slip (wrong unit, missing digit); it would set absurd targets.
    var bodyWarning: String? {
        if let heightCm, !NumberInput.heightCm.contains(heightCm) {
            return "That height doesn't look right. Check the number and the unit."
        }
        if let weightKg, !NumberInput.bodyWeightKg.contains(weightKg) {
            return "That weight doesn't look right. Check the number and the unit."
        }
        return nil
    }

    var goalWarning: String? {
        guard let goalWeightKg, !NumberInput.bodyWeightKg.contains(goalWeightKg) else { return nil }
        return "That goal weight doesn't look right. Check the number and the unit."
    }
}

// MARK: - Sections (shared by onboarding steps and Profile & Goals)

/// Sex, birth date, height, weight, activity.
struct BodySection: View {
    @Binding var draft: ProfileRow
    /// Where the wheels stand while a birth date is chosen for the first time; recorded only when confirmed.
    @State private var birthPick: Date?

    private var birth: Binding<Date> {
        Binding(
            get: { draft.birthDate.flatMap { dayFormatter.date(from: $0) } ?? dayFormatter.date(from: "1990-01-01") ?? latestBirth },
            set: { draft.birthDate = dayFormatter.string(from: $0) })
    }

    /// NutraVision is for people 13 and older (privacy policy, "Children").
    private var latestBirth: Date { Calendar.current.date(byAdding: .year, value: -13, to: Date()) ?? Date() }

    var body: some View {
        Section {
            Picker("Sex", selection: $draft.sex) {
                ForEach(Sex.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
            }
            if let pick = birthPick {
                VStack(alignment: .leading) {
                    Text("Birth date")
                    DatePicker("Birth date", selection: Binding(get: { pick }, set: { birthPick = $0 }), in: ...latestBirth,
                               displayedComponents: .date)
                        .datePickerStyle(.wheel).labelsHidden().frame(maxWidth: .infinity)
                    Button("Use \(pick.formatted(date: .abbreviated, time: .omitted))") {
                        birth.wrappedValue = pick
                        birthPick = nil
                    }
                    .buttonStyle(.borderedProminent).tint(Theme.accent).frame(maxWidth: .infinity)
                }
            } else if draft.birthDate == nil {
                // Asked for, never assumed: doctors identify patients by it, and age limits depend on it.
                LabeledContent("Birth date") {
                    Button("Choose") { birthPick = birth.wrappedValue }
                }
            } else {
                DatePicker("Birth date", selection: birth, in: ...latestBirth, displayedComponents: .date)
            }
            HeightField(cm: $draft.heightCm)
            WeightField(title: "Weight", kg: $draft.weightKg)
            Picker("Activity", selection: $draft.activity) {
                ForEach(Activity.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } header: {
            Text("About you")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let warning = draft.bodyWarning { Text(warning).foregroundStyle(Theme.bad) }
                Text("NutraVision is for people 13 and older.")
            }
        }
    }
}

/// Multi-select conditions; the first one picked is the primary.
struct ConditionsSection: View {
    @Binding var draft: ProfileRow

    var body: some View {
        Section("Health conditions") {
            ForEach(ConditionCatalog.all) { condition in
                Button {
                    draft.conditions = ConditionCatalog.toggling(condition.id, in: draft.conditions)
                } label: {
                    HStack {
                        Image(systemName: condition.icon).foregroundStyle(Theme.accent2).frame(width: 28)
                        VStack(alignment: .leading) {
                            // `Color`, because in a button plain `.primary` and `.secondary` are shades of the tint.
                            Text(condition.name).foregroundStyle(Color.primary)
                            Text(condition.summary).font(.caption).foregroundStyle(Color.secondary)
                        }
                        Spacer()
                        if ConditionCatalog.primaryId(draft.conditions) == condition.id {
                            Text("Primary").font(.caption.bold()).foregroundStyle(Theme.accent)
                        }
                        if ConditionCatalog.normalized(draft.conditions).contains(condition.id) {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accent)
                        }
                    }
                }
            }
        }
    }
}

/// Goal weight and weekly pace (-1...+1 kg/week).
struct GoalSection: View {
    @Binding var draft: ProfileRow
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault

    private var paceLabel: String {
        let rate = unit.value(fromKg: draft.weeklyRateKg)
        if rate == 0 { return "Keep my weight" }
        return "\(rate < 0 ? "Lose" : "Gain") \(abs(rate).formatted(.number.precision(.fractionLength(0...2)))) \(unit.rawValue) a week"
    }

    private var advice: String? {
        if draft.weeklyRateKg < 0,
           !TargetCalculator.allowsWeightLoss(stats: draft.bodyStats, conditionIds: draft.conditions) {
            return "NutraVision doesn't set weight-loss targets during pregnancy, under 18 or when you're underweight. Talk to your doctor first."
        }
        guard let weight = draft.weightKg, let goal = draft.goalWeightKg else { return nil }
        // A calorie target never goes below a safe minimum, which can make the real pace slower than the slider's.
        let real = TargetCalculator.realWeeklyRateKg(stats: draft.bodyStats, conditionIds: draft.conditions,
                                                     weeklyRateKg: draft.weeklyRateKg)
        if draft.weeklyRateKg < 0, real > draft.weeklyRateKg + 0.01, goal < weight, draft.targetsSource == .auto {
            guard real < -0.05, case .weeks(let n) = GoalForecast(weightKg: weight, goalKg: goal, weeklyRateKg: real) else {
                return "Your calorie target is already at the lowest NutraVision sets, so it won't reach this pace. Talk to your doctor before eating less."
            }
            return "Your calorie target stops at the lowest NutraVision sets, so expect a slower pace: about \(n) week\(n == 1 ? "" : "s") to your goal."
        }
        switch GoalForecast(weightKg: weight, goalKg: goal, weeklyRateKg: draft.weeklyRateKg) {
        case .atGoal: return nil
        case .holding: return "Your targets will keep your weight the same. Move the slider to work toward your goal."
        case .wrongWay: return "This pace moves away from your goal weight. Move the slider the other way."
        case .weeks(let n): return "At this pace you'd reach your goal in about \(n) week\(n == 1 ? "" : "s")."
        }
    }

    var body: some View {
        Section {
            WeightField(title: "Goal weight", kg: $draft.goalWeightKg)
            VStack(alignment: .leading) {
                Text(paceLabel).font(.subheadline)
                Slider(value: $draft.weeklyRateKg, in: -1...1, step: 0.25)
                    .accessibilityLabel("Weekly pace")
                    .accessibilityValue(paceLabel)
            }
        } header: {
            Text("Goal")
        } footer: {
            if let warning = draft.goalWarning {
                Text(warning).foregroundStyle(Theme.bad)
            } else if let advice {
                Text(advice)
            }
        }
    }
}

extension Binding where Value == Targets {
    /// One target, held to what a day can hold.
    func held(_ path: WritableKeyPath<Targets, Double>) -> Binding<Double> {
        Binding<Double>(get: { wrappedValue[keyPath: path] }, set: { wrappedValue.set(path, to: $0) })
    }
}

/// Editable daily targets; any edit makes them custom. Protein, carbs and fat can be typed in percent of the calories.
struct TargetsSection: View {
    @Binding var draft: ProfileRow
    @AppStorage(MacroDisplay.percentKey) private var inPercent = false

    /// A field writes its number back when it loses focus. One that wasn't changed must not turn the targets custom.
    private func edit(_ old: Double, _ new: Double, _ apply: (inout Targets) -> Void) {
        guard abs(new - old) > 0.06 else { return }
        apply(&draft.targets)
        draft.targetsSource = .custom
    }

    private func field(_ title: String, _ unit: String, _ path: WritableKeyPath<Targets, Double>) -> some View {
        number(title, unit, Binding(
            get: { draft.targets[keyPath: path] },
            set: { new in
                edit(draft.targets[keyPath: path], new) { targets in
                    if inPercent, path == \Targets.kcal { targets.setKcalKeepingPercents(new) } else { targets.set(path, to: new) }
                }
            }))
    }

    @ViewBuilder private func macroField(_ macro: Macro) -> some View {
        if inPercent {
            number("\(macro.title) (\(Int(draft.targets[keyPath: macro.path].rounded())) g)", "%", Binding(
                get: { draft.targets.percent(macro) },
                set: { new in edit(draft.targets.percent(macro), new) { $0.setPercent(macro, to: new) } }))
        } else {
            field(macro.title, "g", macro.path)
        }
    }

    private func number(_ title: String, _ unit: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(unit, value: value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).numberFieldWidth(90)
            Text(unit).foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
        }
    }

    private var sourceText: String {
        switch draft.targetsSource {
        case .auto: return "Recommended for your body and conditions."
        case .custom: return "Custom targets."
        case .doctor: return "Set by your doctor. Please talk to them before changing a number here: yours would replace it."
        }
    }

    /// Percentages that don't add up mean grams that don't match the calories.
    private var percentText: String? {
        let total = draft.targets.percentTotal
        guard inPercent, abs(total - 100) > 2 else { return nil }
        return "Protein, carbs and fat add up to \(Int(total.rounded()))% of the calories, not 100%."
    }

    var body: some View {
        Section {
            field("Calories", "kcal", \.kcal)
            ForEach(Macro.allCases) { macroField($0) }
            field("Saturated fat", "g", \.satFatG)
            field("Sodium", "mg", \.sodiumMg)
            field("Fiber", "g", \.fiberG)
            Toggle("Add exercise calories to goal", isOn: $draft.addExerciseKcal)
            if draft.backendHasFluidLimit {
                limit("Fluid limit", "ml", \.fluidLimitMl, max: NumberInput.milliliters.upperBound, label: "Daily fluid limit in milliliters")
            }
            if draft.backendHasMinerals {
                limit("Potassium limit", "mg", \.potassiumLimitMg, max: NumberInput.milligrams.upperBound,
                      label: "Daily potassium limit in milligrams")
                limit("Phosphorus limit", "mg", \.phosphorusLimitMg, max: NumberInput.milligrams.upperBound,
                      label: "Daily phosphorus limit in milligrams")
            }
            if draft.targetsSource != .auto {
                Button("Reset to recommended") {
                    draft.targetsSource = .auto
                    draft.recomputeTargets()
                }
            }
        } header: {
            Text("Daily targets")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let percentText { Text(percentText).foregroundStyle(Theme.moderation) }
                Text(sourceText + " Set a fluid, potassium or phosphorus limit only if your doctor or dietitian gave you one.")
            }
        }
    }

    private func limit(_ title: String, _ unit: String, _ path: WritableKeyPath<ProfileRow, Double?>, max: Double,
                       label: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("None", value: Binding(
                get: { draft[keyPath: path] },
                set: { value in draft[keyPath: path] = value.flatMap { $0 > 0 ? min($0, max) : nil } }),
                format: .number.precision(.fractionLength(0)))
                .keyboardType(.numberPad).multilineTextAlignment(.trailing).numberFieldWidth(90)
                .accessibilityLabel(label)
            Text(unit).foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
        }
    }
}

// MARK: - Unit fields (cm/kg are stored; the chosen unit is remembered and used on every screen)

struct HeightField: View {
    @Binding var cm: Double?
    @AppStorage(HeightUnit.storageKey) private var unit = HeightUnit.localDefault
    // Held here, not derived from `cm`: feet alone must not fill in "0" inches under the user's fingers.
    @State private var feet: Double?
    @State private var inches: Double?

    private var typedCm: Double? { feet.map { HeightUnit.cm(feet: $0, inches: inches ?? 0) } }

    var body: some View {
        HStack {
            Text("Height")
            Spacer()
            switch unit {
            case .ftIn:
                TextField("ft", value: $feet, format: .number.precision(.fractionLength(0))).numberFieldWidth(40)
                    .accessibilityLabel("Height, feet")
                Text("ft")
                TextField("in", value: $inches, format: .number.precision(.fractionLength(0...1))).numberFieldWidth(50)
                    .accessibilityLabel("Height, inches")
                Text("in")
            case .cm:
                TextField("cm", value: $cm, format: .number.precision(.fractionLength(0...1))).numberFieldWidth(70)
                    .accessibilityLabel("Height in centimeters")
                Text("cm")
            }
            Picker("Unit", selection: $unit) {
                Text("cm").tag(HeightUnit.cm)
                Text("ft/in").tag(HeightUnit.ftIn)
            }
            .pickerStyle(.menu).labelsHidden().fixedSize()  // or "ft/in" wraps
        }
        .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        .onAppear { split() }
        .onChange(of: cm) { split() }
        .onChange(of: feet) { cmFromTyped() }
        .onChange(of: inches) { cmFromTyped() }
    }

    /// Shows a height that came from elsewhere (the profile, the cm field); what was typed here already matches.
    private func split() {
        guard let cm else {
            if feet != nil { feet = nil; inches = nil }
            return
        }
        if let typedCm, abs(typedCm - cm) < 0.2 { return }
        let parts = HeightUnit.feetAndInches(cm: cm)
        feet = parts.feet
        inches = parts.inches
    }

    private func cmFromTyped() {
        guard let typedCm else { cm = nil; return }
        if let cm, abs(typedCm - cm) < 0.2 { return }  // the same height, rounded for display
        cm = typedCm
    }
}

struct WeightField: View {
    let title: String
    @Binding var kg: Double?
    @AppStorage(WeightUnit.storageKey) private var unit = WeightUnit.localDefault

    private var shown: Binding<Double?> {
        Binding(get: { kg.map(unit.value(fromKg:)) }, set: { kg = $0.map(unit.kg(from:)) })
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(unit.rawValue, value: shown, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).numberFieldWidth(80)
                .accessibilityLabel("\(title) in \(unit.spokenName)")
            WeightUnitPicker(unit: $unit).pickerStyle(.menu)
        }
    }
}

struct WeightUnitPicker: View {
    @Binding var unit: WeightUnit

    var body: some View {
        Picker("Unit", selection: $unit) {
            ForEach(WeightUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .labelsHidden()
    }
}

// MARK: - Profile & Goals

/// Everything editable about the body, conditions, goal and targets, saved in one go.
struct ProfileGoalsView: View {
    @Environment(AppModel.self) private var app
    @State private var draft: ProfileRow
    /// What the draft started from, to tell the user's changes from what changed elsewhere.
    @State private var base: ProfileRow
    @State private var saving = false
    @State private var error: String?
    @State private var saved = false
    @AppStorage(MacroDisplay.percentKey) private var inPercent = false
    @AppStorage(MacroDisplay.netCarbsKey) private var netCarbs = false
    @AppStorage(MilestonesSetting.hiddenKey) private var hidesMilestones = false

    init(profile: ProfileRow) {
        var start = profile
        start.recomputeTargets()
        _draft = State(initialValue: start)
        _base = State(initialValue: start)
    }

    /// Continues from `profile`, keeping what was changed in the form since `start`.
    private func rebase(onto profile: ProfileRow, from start: ProfileRow) {
        var fresh = profile
        fresh.recomputeTargets()
        var next = fresh.applyingChanges(from: start, to: draft)
        next.recomputeTargets()
        base = fresh
        draft = next
    }

    var body: some View {
        Form {
            BodySection(draft: $draft)
            ConditionsSection(draft: $draft)
            GoalSection(draft: $draft)
            TargetsSection(draft: $draft)
            displaySection
            if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            Button {
                Task { await save() }
            } label: {
                if saving {
                    ProgressView()
                } else if saved {
                    Label("Saved", systemImage: "checkmark")
                } else {
                    Text("Save")
                }
            }
            .disabled(saving || !draft.hasUsableBody)
            planSection
            milestonesSection
        }
        .navigationTitle("Profile & Goals")
        .keyboardDoneButton()
        .onChange(of: draft) { _, _ in
            if draft != base { saved = false }
            draft.recomputeTargets()
        }
        // A weigh-in or a doctor's targets, accepted while this form was left open in its tab.
        .onChange(of: app.profile) { _, profile in
            if !saving, let profile, profile.id == base.id { rebase(onto: profile, from: base) }
        }
    }

    private var displaySection: some View {
        Section {
            Picker("Macros in", selection: $inPercent) {
                Text("Grams").tag(false)
                Text("Percent").tag(true)
            }
            Toggle("Show net carbs", isOn: $netCarbs)
        } header: {
            Text("How numbers are shown")
        } footer: {
            Text("Net carbs are carbs minus fiber. If you count carbs for insulin, ask your care team which number to use.")
        }
    }

    private var milestonesSection: some View {
        Section {
            Toggle("Show milestones", isOn: Binding(get: { !hidesMilestones }, set: { hidesMilestones = !$0 }))
        } footer: {
            Text("A private page under Progress with things you've done, such as a first week logged.")
        }
    }

    /// These save on their own screens, and count from the targets as last saved.
    private var planSection: some View {
        Section("Plan the week and the day") {
            NavigationLink { WeekdayGoalsView() } label: {
                planRow("Goals by weekday", app.profile?.higherDaysText ?? "The same every day")
            }
            NavigationLink { MealGoalsView() } label: {
                planRow("Goals per meal", app.profile?.goalSettings.mealSplit == nil ? "Not set" : "Calories and carbs")
            }
            NavigationLink { CalorieCheckView() } label: {
                planRow("Check my calorie target", "Against your diary and weight")
            }
        }
    }

    private func planRow(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func save() async {
        saving = true
        error = nil
        await Keyboard.commit()
        guard draft.hasUsableBody else {
            saving = false  // the form now says which number is wrong
            return
        }
        let sent = draft
        do {
            let current = try await Backend.shared.profile(id: sent.id)
            try await app.saveProfile(current.applyingChanges(from: base, to: sent))
            let unchanged = draft == sent  // something typed while it was saving still needs saving
            if let profile = app.profile, profile.id == sent.id { rebase(onto: profile, from: sent) }
            saved = unchanged
        } catch {
            self.error = error.localizedDescription
        }
        saving = false
    }
}
