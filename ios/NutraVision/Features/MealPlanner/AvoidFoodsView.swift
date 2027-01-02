import NutraCore
import SwiftUI

/// Allergens and ingredients to keep out of the plan. The list never leaves the phone.
struct AvoidFoodsView: View {
    private let choices = PlannerChoices.shared
    @State private var search = ""

    private var foods: [RecipeFood] {
        search.isEmpty ? RecipeLibrary.foods : RecipeLibrary.foods.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            if search.isEmpty {
                Section {
                    ForEach(Allergen.allCases, id: \.self) { allergen in
                        row(allergen.title.prefix(1).uppercased() + allergen.title.dropFirst(), chosen(\.allergens, allergen))
                    }
                } header: {
                    Text("Allergens")
                } footer: {
                    Text(FoodsToAvoid.note + " This list stays on this iPhone and is cleared when you sign out.")
                }
            }
            Section("Ingredients in our recipes") {
                if foods.isEmpty { Text("None of our recipes use this.").foregroundStyle(.secondary) }
                ForEach(foods, id: \.fdcId) { row($0.name, chosen(\.foodIds, $0.fdcId)) }
            }
        }
        .searchable(text: $search, prompt: "Ingredient")
        .navigationTitle("Foods to avoid")
        .navigationBarTitleDisplayMode(.inline)
        // Looking at the list counts as an answer.
        .onAppear {
            choices.open()
            if choices.avoid == nil { choices.avoid = FoodsToAvoid() }
        }
    }

    private func chosen<Value: Hashable>(_ path: WritableKeyPath<FoodsToAvoid, Set<Value>>, _ value: Value) -> Binding<Bool> {
        Binding(get: { choices.avoid?[keyPath: path].contains(value) == true }, set: { on in
            var avoid = choices.avoid ?? FoodsToAvoid()
            avoid[keyPath: path].set(value, on)
            choices.avoid = avoid
        })
    }

    private func row(_ title: String, _ isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack {
                Text(title).foregroundStyle(Color.primary)
                Spacer()
                if isOn.wrappedValue { Image(systemName: "checkmark").foregroundStyle(Theme.accent).accessibilityHidden(true) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}
