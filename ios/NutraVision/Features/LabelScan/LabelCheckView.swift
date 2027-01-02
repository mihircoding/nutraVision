import NutraCore
import SwiftUI
import UIKit

/// What was read from a label beside the photo of it, to compare, correct and name before it is saved.
struct LabelCheckView: View {
    let reading: LabelReading
    let photo: UIImage
    let date: Date
    let onScanAgain: () -> Void
    let onLogged: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay

    private enum Action { case save, log }
    @State private var column: Int
    @State private var name = ""
    @State private var brand = ""
    @State private var servingDesc = ""
    @State private var servingAmount = ""
    @State private var texts: [LabelNutrient: String] = [:]
    @State private var servings = 1.0
    @State private var meal: Meal
    @State private var largePhoto = false
    /// The food as last sent to My Foods, with the id it got.
    @State private var saved: CustomFoodRow?
    @State private var working = false
    @State private var error: String?
    /// Set while asking whether to go on with lines left blank.
    @State private var asking: Action?

    init(reading: LabelReading, photo: UIImage, meal: Meal, date: Date, onScanAgain: @escaping () -> Void, onLogged: @escaping () -> Void) {
        self.reading = reading
        self.photo = photo
        self.date = date
        self.onScanAgain = onScanAgain
        self.onLogged = onLogged
        let first = reading.columns.firstIndex { $0.basis == .serving } ?? 0
        _column = State(initialValue: first)
        _meal = State(initialValue: meal)
        _texts = State(initialValue: Self.texts(reading.columns[first]))
        let serving = reading.serving(of: reading.columns[first])
        _servingDesc = State(initialValue: serving.desc)
        _servingAmount = State(initialValue: serving.amount.map(Self.text) ?? "")
    }

    private static func text(_ value: Double) -> String { String(format: "%g", value) }
    private static func texts(_ column: LabelReading.Column) -> [LabelNutrient: String] { column.values.mapValues(text) }

    // MARK: What is typed

    private var values: [LabelNutrient: Double] {
        texts.compactMap { nutrient, text in NumberInput.parse(text, in: nutrient.range).map { (nutrient, $0) } }
            .reduce(into: [:]) { $0[$1.0] = $1.1 }
    }
    private func isBlank(_ nutrient: LabelNutrient) -> Bool { (texts[nutrient] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    private var blank: [LabelNutrient] { LabelNutrient.allCases.filter { !$0.isOptional && isBlank($0) } }
    private var numbersValid: Bool {
        LabelNutrient.allCases.allSatisfy { NumberInput.isValidOptional(texts[$0] ?? "", in: $0.range) }
            && NumberInput.isValidOptional(servingAmount, in: NumberInput.grams)
    }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var canSave: Bool { !trimmedName.isEmpty && values[.calories] != nil && numbersValid && !working }

    private func food(for userId: UUID) -> CustomFoodRow {
        let brand = brand.trimmingCharacters(in: .whitespaces), desc = servingDesc.trimmingCharacters(in: .whitespaces)
        return CustomFoodRow(userId: userId, name: trimmedName, brand: brand.isEmpty ? nil : brand, servingDesc: desc.isEmpty ? "1 serving" : desc,
                             servingGrams: NumberInput.parse(servingAmount, in: NumberInput.grams).flatMap { $0 > 0 ? $0 : nil },
                             perServing: values.nutrients)
    }

    /// Saved, and not changed since.
    private var isSaved: Bool {
        guard let saved else { return false }
        var same = food(for: saved.userId)
        same.id = saved.id
        return same == saved
    }

    // MARK: Screen

    var body: some View {
        Form {
            photoSection
            Section("Food") {
                TextField("Name", text: $name)
                TextField("Brand (optional)", text: $brand)
                TextField("Serving (e.g. 1 cup)", text: $servingDesc)
                numberField("Serving weight (\(reading.servingUnit), optional)", $servingAmount)
            }
            nutrientSection
            amountSection
            saveSection
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .onChange(of: column) { _, new in fill(from: reading.columns[new]) }
        .confirmationDialog("Some lines are blank", isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } }),
                            titleVisibility: .visible, presenting: asking) { action in
            Button("Count them as 0") { run(action) }
            Button("Go back", role: .cancel) {}
        } message: { _ in
            Text("Not filled in: \(blank.map(\.rawValue).joined(separator: ", ")). They would count as 0 in your diary. If the label lists them, type them in first.")
        }
    }

    private var photoSection: some View {
        Section {
            Button { largePhoto.toggle() } label: {
                Image(uiImage: photo).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: largePhoto ? 700 : 240)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Your photo of the label")
            .accessibilityHint(largePhoto ? "Makes it smaller" : "Makes it larger")
            if reading.columns.count > 1 {
                Picker("Numbers", selection: $column) {
                    ForEach(reading.columns.indices, id: \.self) { Text(reading.columns[$0].basis.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            Button("Scan again", action: onScanAgain)
        } footer: {
            Text("Read on this iPhone; the photo isn't sent anywhere. Compare every number with the label.")
        }
    }

    private var nutrientSection: some View {
        Section {
            ForEach(LabelNutrient.allCases, id: \.self) { nutrient in
                VStack(alignment: .leading, spacing: 2) {
                    numberField("\(nutrient.title) (\(nutrient.unit))",
                                Binding(get: { texts[nutrient] ?? "" }, set: { texts[nutrient] = $0 }),
                                placeholder: nutrient.isOptional ? "not listed" : "missing")
                    if !nutrient.isOptional && isBlank(nutrient) {
                        Label("Not found. Type it from the label.", systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(Theme.moderation)
                    }
                }
            }
        } header: {
            Text(reading.columns[column].basis.title)
        } footer: {
            if !numbersValid {
                Text("Check the numbers: up to 10,000 kcal, 5,000 g and 100,000 mg.").foregroundStyle(Theme.bad)
            } else if values.lookWrong {
                Text("These numbers don't add up, so one may be misread. Compare them with the label.").foregroundStyle(Theme.moderation)
            }
        }
    }

    private var amountSection: some View {
        Section("How much you had") {
            Stepper(value: $servings, in: 0.25...100, step: 0.25) {
                Text("Servings: \(servings, format: .number.precision(.fractionLength(0...2)))")
            }
            Picker("Meal", selection: $meal) {
                ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if values[.calories] != nil {
                let total = values.nutrients.scaled(by: servings)
                LabeledContent("Calories", value: "\(Int(total.kcal.rounded())) kcal")
                VerdictBadge(verdict: app.verdict(name: trimmedName, item: total, day: logDay),
                             missing: app.missing(blank.map(\.rawValue), in: [total]))
            }
        }
    }

    private var saveSection: some View {
        Section {
            if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
            Button { start(.log) } label: { Text("Add to diary").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(!canSave)
            if isSaved {
                Label("Saved to My Foods", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.good)
            } else {
                Button { start(.save) } label: { Text("Save to My Foods").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
                    .disabled(!canSave)
            }
        } footer: {
            if trimmedName.isEmpty { Text("Give the food a name first.") }
        }
    }

    private func numberField(_ title: String, _ text: Binding<String>, placeholder: String = "") -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: text).keyboardType(.decimalPad).multilineTextAlignment(.trailing).numberFieldWidth(90)
                .accessibilityLabel(title)
        }
    }

    // MARK: Actions

    private func fill(from column: LabelReading.Column) {
        texts = Self.texts(column)
        let serving = reading.serving(of: column)
        servingDesc = serving.desc
        servingAmount = serving.amount.map(Self.text) ?? ""
    }

    private func start(_ action: Action) {
        if blank.isEmpty { run(action) } else { asking = action }
    }

    private func run(_ action: Action) {
        guard let userId = Backend.shared.userId, !working else { return }
        working = true
        error = nil
        let food = food(for: userId)
        let savedId = isSaved ? saved?.id : nil
        Task {
            defer { working = false }
            do {
                switch action {
                case .save:
                    // Not the row the server returns: it can lack what an older database has no column for.
                    var sent = food
                    sent.id = try await Backend.shared.insertCustomFood(food).id
                    saved = sent
                case .log:
                    try await app.addLogs([FoodLogRow(label: food, savedId: savedId, servings: servings, date: date, meal: meal)])
                    onLogged()
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private extension FoodLogRow {
    /// Like logging one of My Foods, with a link to it if it was saved there.
    init(label food: CustomFoodRow, savedId: UUID?, servings: Double, date: Date, meal: Meal) {
        self.init(userId: food.userId, loggedAt: Self.loggedAt(for: date), meal: meal, name: food.name, brand: food.brand,
                  servingDesc: food.servingDesc, servingGrams: food.servingGrams, servings: servings,
                  perServing: food.perServing, source: .manual, sourceRef: savedId?.uuidString)
    }
}
