import NutraCore
import SwiftUI

/// Scan result for photo, barcode and glasses scans: editable grams per item, live verdict, Add / Skip.
struct ScanResultCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @Binding var items: [AnalyzedItem]
    /// The meal picker's selection, for a caller with its own Add button; otherwise the card keeps it.
    var meal: Binding<Meal>? = nil
    let onAdd: (Meal) -> Void
    let onSkip: () -> Void
    @State private var ownMeal = MealSlot.meal(at: Date())

    private var selectedMeal: Binding<Meal> { meal ?? $ownMeal }
    private var total: Nutrients { items.map(\.nutrients).sum() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach($items) { $item in
                HStack(alignment: .top) {
                    ScanItemRow(item: $item)
                    // The AI can see things that aren't there (a garnish, the plate); let the user drop them.
                    Button { items.removeAll { $0.id == item.id } } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(item.name)")
                }
                Divider()
            }
            HStack {
                Text("Total").font(.headline)
                Spacer()
                Text("\(Int(total.kcal.rounded())) kcal").font(.headline).monospacedDigit()
            }
            Text("P \(Int(total.proteinG.rounded())) g · C \(Int(total.carbsG.rounded())) g · F \(Int(total.fatG.rounded())) g")
                .font(.footnote).foregroundStyle(.secondary)
            VerdictBadge(verdict: app.verdict(name: items.map(\.name).joined(separator: "\n"), item: total, day: logDay),
                         missing: app.missing(items.flatMap { $0.missing ?? [] }, in: items.map(\.nutrients)))
            if items.contains(where: { $0.source == .off }) { OpenFoodFactsCredit() }
            Picker("Meal", selection: selectedMeal) {
                ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            HStack {
                Button("Skip", role: .cancel, action: onSkip).buttonStyle(.bordered)
                Button { onAdd(selectedMeal.wrappedValue) } label: { Text("Add").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(Theme.accent)
                    .disabled(items.isEmpty || items.contains { $0.grams <= 0 })
            }
        }
        .padding()
    }
}

/// Open Food Facts' license asks for its name, the license and a link wherever its data is shown.
struct OpenFoodFactsCredit: View {
    var body: some View {
        Link("Data from Open Food Facts (Open Database License)", destination: URL(string: "https://openfoodfacts.org")!)
            .font(.caption)
    }
}

private struct ScanItemRow: View {
    @Binding var item: AnalyzedItem
    /// The values as scanned: later edits rescale from here, so rounding never compounds.
    @State private var base: AnalyzedItem
    @State private var text: String

    init(item: Binding<AnalyzedItem>) {
        _item = item
        _base = State(initialValue: item.wrappedValue)
        _text = State(initialValue: String(Int(item.wrappedValue.grams.rounded())))
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(item.name).font(.subheadline.bold())
                if item.grams > 0 {
                    Text("\(Int(item.nutrients.kcal.rounded())) kcal · \(item.confidence.rawValue) confidence")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Text("Enter the amount, or remove it").font(.footnote).foregroundStyle(Theme.bad)
                }
            }
            Spacer()
            TextField(item.unit, text: $text)
                .accessibilityLabel(item.unit == "ml" ? "Milliliters" : "Grams")
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .numberFieldWidth(64)
                .textFieldStyle(.roundedBorder)
            Text(item.unit).foregroundStyle(.secondary)
        }
        .onChange(of: text) { _, newValue in
            guard let grams = NumberInput.parse(newValue, in: NumberInput.grams), grams > 0 else {
                // Not the last valid amount: the field no longer shows it. 0 keeps the card from being added.
                item.grams = 0
                item.nutrients = .zero
                return
            }
            item.grams = grams
            item.nutrients = base.grams > 0 ? base.nutrients.scaled(by: grams / base.grams) : base.nutrients
        }
    }
}
