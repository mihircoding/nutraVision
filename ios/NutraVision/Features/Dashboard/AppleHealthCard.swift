import SwiftUI

/// Offers Apple Health on the dashboard until it's connected or the user says no; it stays under More either way.
struct AppleHealthCard: View {
    @AppStorage private var dismissed: Bool
    @State private var showing = false

    init() {
        _dismissed = AppStorage(wrappedValue: false, "healthCard.dismissed.\(Backend.shared.userId?.uuidString ?? "")")
    }

    var body: some View {
        Group {
            if HealthSync.isAvailable && !HealthSync.shared.isConnected && !dismissed {
                HStack(spacing: 12) {
                    Button { showing = true } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "heart.fill").font(.title3).foregroundStyle(.pink)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Connect Apple Health").font(.subheadline.weight(.semibold))
                                Text("Bring in your steps, workouts and weight.").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button { dismissed = true } label: {
                        Image(systemName: "xmark").font(.footnote).foregroundStyle(.secondary).padding(8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hide the Apple Health card")
                }
                .padding(12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        // Outside the `if`: connecting removes the card, and must not close the sheet that says it worked.
        .sheet(isPresented: $showing) {
            NavigationStack {
                AppleHealthView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showing = false } } }
            }
        }
    }
}
