import Charts
import NutraCore
import SwiftUI

/// Today's drinks, the last seven days, and the person's own goal and drink sizes. With a fluid limit there is no goal.
struct WaterView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(VolumeUnit.storageKey) private var unit = VolumeUnit.ml
    private var settings: WaterSettingsModel { .shared }
    @State private var week: WaterWeek?
    @State private var error: String?
    @State private var settingsError: String?
    @State private var editing = false

    private var aim: WaterAim { settings.aim(for: app.profile) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                FluidCard(showsLink: false) { Task { await loadWeek() } }
                weekCard
                aimCard
                HStack {
                    Text("Unit")
                    Spacer()
                    Picker("Unit", selection: $unit) {
                        ForEach(VolumeUnit.allCases, id: \.self) { Text($0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented).fixedSize()
                }
                .card()
            }
            .padding()
        }
        .navigationTitle("Water & fluids")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editing) {
            EditWaterSettings(goalMl: settings.goalMl, sizes: settings.sizes, offersGoal: offersGoal, unit: unit)
        }
        .task(id: DayKey.key(for: app.today?.date ?? Date())) {
            await loadWeek()
            await loadSettings()
        }
        .refreshable {
            await loadWeek()
            await loadSettings()
        }
    }

    private var offersGoal: Bool {
        switch aim {
        case .none, .goal: return true
        case .limit, .askCareTeam: return false
        }
    }

    // MARK: Week

    private var weekCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last 7 days").font(.headline)
            if let error { InlineError(message: error) { Task { await loadWeek() } } }
            if let week {
                if week.logged.isEmpty {
                    Text("Nothing logged yet.").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    WaterChart(week: week, aim: aim, unit: unit)
                    if let average = week.averageMl {
                        Text("Average on logged days: \(unit.format(ml: average))").font(.subheadline)
                    }
                    if let summary = week.summary(aim) { Text(summary).font(.subheadline).foregroundStyle(.secondary) }
                }
            } else if error == nil {
                EmptyNote("", loaded: false, failed: false)
            }
        }
        .card()
    }

    // MARK: Goal or limit

    private var aimCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch aim {
            case .limit(let limit):
                Text("Your fluid limit: \(unit.format(ml: limit)) a day").font(.headline)
                Text("This is the most to drink in a day, not an amount to reach. Change it in Profile & Goals when your care team does.")
                    .font(.subheadline).foregroundStyle(.secondary)
            case .askCareTeam:
                Text("Ask how much is right for you").font(.headline)
                Text("With heart, kidney or liver disease, drinking too much can be harmful, so there is no goal here. If your care team gives you a limit, add it in Profile & Goals.")
                    .font(.subheadline).foregroundStyle(.secondary)
            case .goal(let goal):
                Text("Your goal: \(unit.format(ml: goal)) a day").font(.headline)
                needs
            case .none:
                Text("No daily goal").font(.headline)
                needs
            }
            if let settingsError {
                InlineError(message: settingsError) { Task { await loadSettings() } }
            } else if settings.isLoaded {
                Button(offersGoal ? "Change goal and drink sizes" : "Change drink sizes") { editing = true }.buttonStyle(.bordered)
            }
        }
        .card()
    }

    private var needs: some View {
        Text("How much you need depends on your body, the weather and how active you are. If a doctor told you to drink less, follow that.")
            .font(.subheadline).foregroundStyle(.secondary)
    }

    // MARK: Loading

    private func loadWeek() async {
        guard let userId = Backend.shared.userId else { return }
        let now = Date()
        let start = WaterWeek([], now: now).days.first?.day ?? now.addingTimeInterval(-6 * 86_400)
        do {
            let drinks = try await Backend.shared.fluids(userId: userId, from: start, to: Backend.dayInterval(now).end)
            week = WaterWeek(drinks.map { (at: $0.loggedAt, ml: $0.ml) }, now: now)
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }

    private func loadSettings() async {
        do {
            try await settings.load()
            settingsError = nil
        } catch {
            if Task.isCancelled { return }
            settingsError = error.localizedDescription
        }
    }
}

private extension View {
    func card() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct WaterChart: View {
    let week: WaterWeek
    let aim: WaterAim
    let unit: VolumeUnit

    private var line: (ml: Double, name: String)? {
        switch aim {
        case .limit(let ml): return (ml, "Limit")
        case .goal(let ml): return (ml, "Goal")
        case .none, .askCareTeam: return nil
        }
    }

    private func isOver(_ day: WaterWeek.Day) -> Bool {
        if case .limit(let limit) = aim { return day.ml > limit }
        return false
    }

    private var top: Double { max(week.days.map(\.ml).max() ?? 0, line?.ml ?? 0, 500) * 1.2 }

    var body: some View {
        Chart {
            ForEach(week.days) { day in
                BarMark(x: .value("Day", day.day, unit: .day), y: .value("Drinks", unit.value(fromMl: day.ml)), width: .fixed(22))
                    .foregroundStyle(isOver(day) ? Theme.bad : Color.blue)
                    .cornerRadius(3)
            }
            if let line {
                RuleMark(y: .value(line.name, unit.value(fromMl: line.ml)))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .annotation(position: .top, alignment: .leading) {
                        Text(line.name).font(.caption2).foregroundStyle(Color.secondary)
                    }
            }
        }
        .chartYScale(domain: 0...unit.value(fromMl: top))
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
            }
        }
        .frame(height: 160)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Drinks, last 7 days")
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        week.logged.map { day in
            "\(day.day.formatted(.dateTime.weekday(.wide))): \(unit.spoken(ml: day.ml))\(isOver(day) ? ", over your limit" : "")"
        }
        .joined(separator: ". ")
    }
}

private struct EditWaterSettings: View {
    let offersGoal: Bool
    let unit: VolumeUnit
    private let savedGoal: Int?

    @Environment(\.dismiss) private var dismiss
    @State private var goal: String
    @State private var sizes: [Int]
    @State private var newSize = ""
    @State private var saving = false
    @State private var error: String?

    init(goalMl: Int?, sizes: [Int], offersGoal: Bool, unit: VolumeUnit) {
        self.offersGoal = offersGoal
        self.unit = unit
        savedGoal = goalMl
        _goal = State(initialValue: goalMl.map { unit.number(ml: Double($0)) } ?? "")
        _sizes = State(initialValue: sizes)
    }

    private func ml(_ text: String) -> Double? {
        NumberInput.parse(text, in: NumberInput.milliliters).map { unit.ml(from: $0) }
    }

    private var goalMl: Int? { ml(goal).flatMap { WaterAim.goalMl.contains($0.rounded()) ? Int($0.rounded()) : nil } }
    private var goalIsEmpty: Bool { goal.trimmingCharacters(in: .whitespaces).isEmpty }
    private var goalOK: Bool { !offersGoal || goalIsEmpty || goalMl != nil }
    private var typedSize: Int? {
        ml(newSize).flatMap { WaterSizes.range.contains(Int($0.rounded())) ? Int($0.rounded()) : nil }
    }

    var body: some View {
        NavigationStack {
            Form {
                if offersGoal {
                    Section {
                        field("Daily goal", "No goal", $goal, label: "Daily goal in \(unit.spokenName)")
                    } footer: {
                        VStack(alignment: .leading, spacing: 4) {
                            if !goalOK {
                                Text("Choose between \(unit.format(ml: WaterAim.goalMl.lowerBound)) and \(unit.format(ml: WaterAim.goalMl.upperBound)). Drinking much more can be dangerous.")
                                    .foregroundStyle(Theme.bad)
                            }
                            Text("Leave it empty for no goal.")
                        }
                    }
                }
                Section {
                    ForEach(sizes, id: \.self) { size in
                        HStack {
                            Text(unit.format(ml: Double(size)))
                            Spacer()
                            Button { sizes.removeAll { $0 == size } } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(Theme.bad)
                            }
                            .buttonStyle(.borderless)
                            .disabled(sizes.count == 1)
                            .accessibilityLabel("Remove \(unit.spoken(ml: Double(size)))")
                        }
                    }
                    if sizes.count < WaterSizes.most {
                        field("New size", "0", $newSize, label: "New size in \(unit.spokenName)")
                        Button("Add size") {
                            if let typedSize { sizes = WaterSizes.cleaned(sizes + [typedSize]) }
                            newSize = ""
                        }
                        .disabled(typedSize == nil)
                    }
                } header: {
                    Text("Drink sizes")
                } footer: {
                    Text("Up to \(WaterSizes.most) buttons, from \(unit.format(ml: Double(WaterSizes.range.lowerBound))) to \(unit.format(ml: Double(WaterSizes.range.upperBound))).")
                }
                if let error { Section { InlineError(message: error) { save() } } }
            }
            .keyboardDoneButton()
            .navigationTitle("Water settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving || !goalOK) }
            }
        }
    }

    private func field(_ title: String, _ empty: String, _ text: Binding<String>, label: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(empty, text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                .accessibilityLabel(label)
            Text(unit.symbol).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                // A size typed but not added yet was meant too. A goal that isn't offered now is kept for later, unseen.
                try await WaterSettingsModel.shared.save(goalMl: offersGoal ? goalMl : savedGoal,
                                                         sizes: sizes + [typedSize].compactMap { $0 })
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
