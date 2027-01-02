import NutraCore
import SwiftUI

/// Chooses the dashboard's cards and their order. Changes apply at once.
struct DashboardEditor: View {
    @Binding var saved: String
    let conditions: [String]
    let uses: DashboardCard.Uses

    @Environment(\.dismiss) private var dismiss

    private var shown: [DashboardCard] { DashboardCard.shown(saved: saved, conditions: conditions, uses: uses) }
    private var required: [DashboardCard] { DashboardCard.required(uses: uses) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(shown) { card in
                        Text(card.title)
                            .deleteDisabled(required.contains(card))
                    }
                    .onMove { from, to in
                        var next = shown
                        next.move(fromOffsets: from, toOffset: to)
                        save(next)
                    }
                    .onDelete { offsets in
                        var next = shown
                        next.remove(atOffsets: offsets)
                        save(next)
                    }
                } header: {
                    Text("On your dashboard")
                } footer: {
                    Text((required.contains(.fluids) ? "Water & fluids stays while you have a fluid limit. " : "")
                         + "Your calories and any safety warnings always show.")
                }
                let hidden = DashboardCard.allCases.filter { !shown.contains($0) }
                if !hidden.isEmpty {
                    Section("More cards") {
                        ForEach(hidden) { card in
                            Button { save(shown + [card]) } label: {
                                Label { Text(card.title).foregroundStyle(Color.primary) } icon: {
                                    Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                                }
                            }
                            .buttonStyle(.borderless)  // or a row in edit mode swallows the tap
                            .accessibilityLabel("Add \(card.title)")
                        }
                    }
                }
                if !saved.isEmpty {
                    Section { Button("Reset to recommended") { saved = "" }.buttonStyle(.borderless) }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Edit dashboard")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func save(_ cards: [DashboardCard]) { saved = DashboardCard.encode(cards) }
}
