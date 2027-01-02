import NutraCore
import SwiftUI

/// Type or dictate a meal -> analyze-text -> foods to check -> one food_logs row per food.
struct DescribeMealSheet: View {
    @State private var meal: Meal
    let date: Date
    var onLogged: () -> Void = {}

    init(meal: Meal, date: Date, onLogged: @escaping () -> Void = {}) {
        _meal = State(initialValue: meal)
        self.date = date
        self.onLogged = onLogged
    }

    @Environment(\.dismiss) private var dismiss
    @AppStorage(AIConsent.key) private var aiConsent = false
    @State private var text = ""
    @State private var working = false
    @State private var error: String?
    @State private var showResult = false
    @State private var entries: [MealEntry] = []
    @State private var notes = ""
    @State private var scanId = UUID()
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Group {
                if !aiConsent {
                    AIConsentView(onContinue: { aiConsent = true }, onCancel: { dismiss() })
                } else if showResult {
                    result
                } else {
                    write
                }
            }
            .navigationTitle("Describe a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private var write: some View {
        Form {
            Section {
                TextField("Two eggs, toast with butter and a coffee with milk", text: $text, axis: .vertical)
                    .lineLimit(4...10)
                    .focused($typing)
                    .accessibilityLabel("What you ate or drank")
                    .onChange(of: text) { _, new in text = MealText.clipped(new, to: MealText.descriptionLimit) }
            } header: {
                Text("What did you eat or drink?")
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if text.utf16.count >= MealText.descriptionLimit {
                        Text("That's as long as it can be. Add the rest as a second meal.").foregroundStyle(Theme.moderation)
                    }
                    Text("Amounts and cooking help, such as \"fried in oil\" or \"a large bowl\". To speak instead, tap the microphone on the keyboard.")
                    Label("Describe only the food. Leave out names and health details: this text is sent to Claude, an AI model made by Anthropic.",
                          systemImage: "lock")
                }
            }
            Section {
                if let error { Text(error).foregroundStyle(Theme.bad).font(.footnote) }
                Button { find() } label: {
                    if working {
                        ProgressView("Finding the foods...").frame(maxWidth: .infinity)
                    } else {
                        Text(error == nil ? "Find the foods" : "Try again").frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent)
                .disabled(working || !MealText.isUsable(text))
            }
        }
        .disabled(working)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { typing = true }
    }

    private var result: some View {
        ScrollView {
            if !notes.isEmpty {
                Text(notes).font(.footnote).foregroundStyle(.secondary).padding([.horizontal, .top])
            }
            MealEstimateCard(entries: $entries, meal: $meal, date: date, scanId: scanId,
                             hint: "These are estimates from your description. Check the amounts before you add them.",
                             onLogged: { onLogged(); dismiss() }, onSkip: { dismiss() })
            Button("Change the description") { showResult = false }.padding(.bottom)
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
    }

    private func find() {
        typing = false
        working = true
        error = nil
        let asked = text
        Task {
            defer { working = false }
            do {
                let found = try await Backend.shared.analyzeText(asked)
                guard found.isFood, !found.items.isEmpty else {
                    error = found.notes.isEmpty ? "No food found in that description. Try naming each food." : found.notes
                    return
                }
                entries = found.items.map(MealEntry.init(scanned:))
                notes = found.notes
                scanId = UUID()
                showResult = true
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
