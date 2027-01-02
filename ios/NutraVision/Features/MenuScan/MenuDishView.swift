import NutraCore
import SwiftUI

/// One dish from a scanned menu: why it fits or doesn't, what to ask for, how much of it, and Add.
struct MenuDishView: View {
    let dish: MenuDish
    let restaurant: String
    let scanId: UUID
    let date: Date
    let onLogged: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.logDay) private var logDay
    @State private var portion = 1.0
    @State private var meal: Meal
    @State private var saving = false
    @State private var error: String?

    init(dish: MenuDish, restaurant: String, scanId: UUID, meal: Meal, date: Date, onLogged: @escaping () -> Void) {
        self.dish = dish
        self.restaurant = restaurant
        self.scanId = scanId
        self.date = date
        self.onLogged = onLogged
        _meal = State(initialValue: meal)
    }

    private static let portions: [Double] = [0.25, 0.5, 0.75, 1, 1.5, 2]

    private func title(_ portion: Double) -> String {
        switch portion {
        case 0.25: return "A quarter"
        case 0.5: return "Half"
        case 0.75: return "Three quarters"
        case 1: return "All of it"
        case 1.5: return "One and a half"
        default: return "Two"
        }
    }

    var body: some View {
        let diner = app.menuDiner(day: logDay)
        let fit = MenuRanking.fit(dish, for: diner, portion: portion)
        Form {
            Section {
                Text(dish.name).font(.headline)
                if !dish.description.isEmpty { Text(dish.description).foregroundStyle(.secondary) }
                if !dish.price.isEmpty { Text(dish.price).foregroundStyle(.secondary) }
            }
            Section("Fit for you") {
                Label(fit.label, systemImage: "circle.fill").font(.subheadline.bold()).foregroundStyle(fit.level.color)
                ForEach(fit.reasons, id: \.text) { Text($0.text).font(.footnote) }
            }
            requests(MenuRanking.requests(dish, for: diner, portion: portion))
            Section("Allergens") {
                Text(dish.allergenNote ?? "The menu gives no sign of common allergens. That doesn't mean there are none.")
                Text("This is a guess from the menu. If you have an allergy or celiac disease, always ask the staff.")
                    .font(.footnote).foregroundStyle(Theme.moderation)
            }
            Section("Amount") {
                Picker("How much you eat", selection: $portion) {
                    ForEach(Self.portions, id: \.self) { Text(title($0)).tag($0) }
                }
                Picker("Meal", selection: $meal) {
                    ForEach(Meal.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            Section {
                NutritionLabel(nutrients: dish.nutrients.scaled(by: portion))
            } header: {
                Text("Estimated nutrition")
            } footer: {
                Text("An AI estimate for a typical restaurant portion, \(dish.confidence.rawValue) confidence. The real dish can differ a lot.")
            }
            Section {
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                Button(action: add) {
                    Text(error == nil ? "Add to diary" : "Retry").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(saving)
            }
        }
        .navigationTitle("Dish")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func requests(_ requests: [String]) -> some View {
        if !requests.isEmpty {
            Section("Ask the kitchen") {
                ForEach(requests, id: \.self) { Label($0, systemImage: "text.bubble").font(.subheadline) }
            }
        }
    }

    private func add() {
        guard let userId = Backend.shared.userId, !saving else { return }
        saving = true
        error = nil
        let row = FoodLogRow(dish: dish, portion: portion, restaurant: restaurant, userId: userId, date: date, meal: meal, scanId: scanId)
        Task {
            defer { saving = false }
            do {
                try await app.addLogs([row])
                onLogged()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
