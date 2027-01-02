import NutraCore
import SwiftUI

/// Copies foods from any earlier day to `date`: one meal, or each to the meal it was in. Present as a sheet.
struct CopyFromDayView: View {
    let userId: UUID
    let date: Date
    /// Nil copies a whole day.
    let meal: Meal?
    let onCopied: () async -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var source: Date
    private let latest: Date
    @State private var rows: [FoodLogRow] = []
    @State private var loaded = false
    @State private var chosen: Set<UUID> = []
    @State private var retryTick = 0
    @State private var loadError: String?
    @State private var copyError: String?
    @State private var saving = false

    init(userId: UUID, date: Date, meal: Meal?, onCopied: @escaping () async -> Void) {
        self.userId = userId
        self.date = date
        self.meal = meal
        self.onCopied = onCopied
        let dayBefore = Calendar.current.date(byAdding: .day, value: -1, to: date) ?? date
        latest = dayBefore
        _source = State(initialValue: dayBefore)
    }

    private var targetName: String {
        Calendar.current.isDateInToday(date) ? "today" : date.formatted(.dateTime.weekday().month().day())
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    DatePicker("Copy from", selection: $source, in: ...latest, displayedComponents: .date)
                } footer: {
                    Text(meal.map { "The foods you choose go to \($0.title.lowercased()), \(targetName)." }
                         ?? "Each food goes to the same meal, \(targetName).")
                }
                if let loadError {
                    InlineError(message: loadError) { retryTick += 1 }
                } else if !loaded {
                    ProgressView().frame(maxWidth: .infinity)
                } else if rows.isEmpty {
                    Text("Nothing was logged that day.").foregroundStyle(.secondary)
                } else {
                    Button(chosen.count == rows.count ? "Choose none" : "Choose all") {
                        chosen = chosen.count == rows.count ? [] : Set(rows.map(\.id))
                    }
                    ForEach(Meal.allCases, id: \.self) { section($0) }
                }
                if let copyError { Text(copyError).font(.footnote).foregroundStyle(Theme.bad) }
            }
            .navigationTitle(meal.map { "Copy to \($0.title.lowercased())" } ?? "Copy a day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(chosen.isEmpty ? "Copy" : "Copy \(chosen.count)") { copy() }.disabled(saving || chosen.isEmpty)
                }
            }
            .task(id: "\(DayKey.key(for: source))|\(retryTick)") { await load() }
        }
        .interactiveDismissDisabled(saving)
    }

    @ViewBuilder private func section(_ group: Meal) -> some View {
        let foods = rows.filter { $0.meal == group }
        if !foods.isEmpty {
            Section(group.title) {
                ForEach(foods) { row in
                    let isOn = chosen.contains(row.id)
                    Button {
                        if isOn { chosen.remove(row.id) } else { chosen.insert(row.id) }
                    } label: {
                        HStack {
                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isOn ? Theme.accent2 : Color.secondary).accessibilityHidden(true)
                            SavedFoodLabel(food: SavedFood(log: row))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    private func load() async {
        loaded = false
        loadError = nil
        rows = []
        chosen = []
        do {
            let found = try await Backend.shared.foodLogs(userId: userId, day: source)
            try Task.checkCancellation()  // another day was picked meanwhile
            rows = found
            chosen = Set(found.filter { meal == nil || $0.meal == meal }.map(\.id))
            loaded = true
        } catch {
            if !Task.isCancelled { loadError = error.localizedDescription }
        }
    }

    private func copy() {
        saving = true
        copyError = nil
        let loggedAt = FoodLogRow.loggedAt(for: date)
        let copies = rows.filter { chosen.contains($0.id) }.map { $0.copied(loggedAt: loggedAt, meal: meal) }
        Task {
            defer { saving = false }
            do {
                try await app.addLogs(copies)
                await onCopied()
                dismiss()
            } catch {
                copyError = error.localizedDescription
            }
        }
    }
}
