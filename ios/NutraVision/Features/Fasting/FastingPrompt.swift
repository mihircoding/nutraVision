import NutraCore
import SwiftUI

/// Asks, without getting in the way, whether to end the fast after food was logged during it.
private struct FastingPrompt: ViewModifier {
    @Environment(AppModel.self) private var app
    private var model: FastingModel { .shared }
    @State private var error: String?
    @State private var busy = false
    /// Changes when the person chose to keep fasting, so the question goes away.
    @State private var answers = 0

    /// Foods eaten during the running fast that haven't been asked about yet, and all of them.
    private var foods: (fast: FastRow, all: [FoodLogRow])? {
        _ = answers
        guard let fast = model.running(), let logs = app.today?.logs else { return nil }
        let during = logs.filter { FastingRules.breaksFast(fast.span, foodAt: $0.loggedAt, kcal: $0.total.kcal) }
        return during.contains { !FastingPromptMemory.contains($0.id) } ? (fast, during) : nil
    }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top) {
                if let foods { question(foods.fast, foods.all) }
            }
            .task(id: app.logsVersion) {
                // Best effort: without the fasts there is just no question.
                if !model.isLoaded { try? await model.load() }
            }
    }

    private func question(_ fast: FastRow, _ foods: [FoodLogRow]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("You logged food during your fast. Do you want to end it?").font(.subheadline)
            if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            HStack {
                Button("End the fast") { end(fast, foods) }.buttonStyle(.borderedProminent).tint(Theme.accent2)
                Button("Keep it going") {
                    FastingPromptMemory.remember(foods.map(\.id))
                    answers += 1
                }
                .buttonStyle(.bordered)
            }
            .controlSize(.small)
            .disabled(busy)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
        .accessibilityElement(children: .contain)
    }

    private func end(_ fast: FastRow, _ foods: [FoodLogRow]) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await model.stop(fast, at: foods.map(\.loggedAt).min() ?? Date())
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

extension View {
    /// For the patient's tabs: one question at the top of whatever they are looking at.
    func asksToEndFast() -> some View { modifier(FastingPrompt()) }
}
