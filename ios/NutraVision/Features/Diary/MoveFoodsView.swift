import NutraCore
import SwiftUI

/// Moves or copies diary entries to another day or meal. Present as a sheet.
struct MoveFoodsView: View {
    let rows: [FoodLogRow]
    let copying: Bool
    /// The day they are on.
    let day: Date
    let onDone: () async -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var target: Date
    /// Nil keeps each in its own meal.
    @State private var meal: Meal?
    @State private var saving = false
    @State private var error: String?

    init(rows: [FoodLogRow], copying: Bool, day: Date, onDone: @escaping () async -> Void) {
        self.rows = rows
        self.copying = copying
        self.day = day
        self.onDone = onDone
        _target = State(initialValue: copying ? Date() : day)  // a copy is mostly to eat it again today
        let meals = Set(rows.map(\.meal))
        _meal = State(initialValue: meals.count == 1 ? meals.first : nil)
    }

    private var sameDay: Bool { Calendar.current.isDate(target, inSameDayAs: day) }
    private var sameMeal: Bool { meal == nil || rows.allSatisfy { $0.meal == meal } }
    private var mixed: Bool { Set(rows.map(\.meal)).count > 1 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Day", selection: $target, displayedComponents: .date)
                    Picker("Meal", selection: $meal) {
                        if mixed { Text("Same as now").tag(Meal?.none) }
                        ForEach(Meal.allCases, id: \.self) { Text($0.title).tag(Meal?.some($0)) }
                    }
                }
                Section(rows.count == 1 ? "1 food" : "\(rows.count) foods") {
                    ForEach(rows) { SavedFoodLabel(food: SavedFood(log: $0)) }
                }
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            }
            .navigationTitle(copying ? "Copy" : "Move")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(copying ? "Copy" : "Move") { run() }.disabled(saving || (!copying && sameDay && sameMeal))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(saving)
    }

    private func run() {
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                if copying {
                    let loggedAt = FoodLogRow.loggedAt(for: target)
                    try await app.addLogs(rows.map { $0.copied(loggedAt: loggedAt, meal: meal) })
                } else {
                    try await app.moveLogs(rows, to: sameDay ? nil : target, meal: meal)
                }
                await onDone()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
