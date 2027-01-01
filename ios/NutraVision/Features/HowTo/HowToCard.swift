import SwiftUI

/// "New here? Watch how it works" for the Dashboard, until the user closes it. Remembered for each account.
struct HowToCard: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let id = app.profile?.id { DismissibleCard(userId: id).id(id) }
    }
}

private struct DismissibleCard: View {
    @AppStorage private var dismissed: Bool
    @State private var showVideo = false

    init(userId: UUID) {
        _dismissed = AppStorage(wrappedValue: false, "howTo.dismissed.\(userId.uuidString)")
    }

    var body: some View {
        if !dismissed {
            HStack(spacing: 4) {
                Button { showVideo = true } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.circle.fill").font(.title).foregroundStyle(Theme.accent2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("New here?").font(.subheadline.weight(.semibold))
                            Text("Watch how it works").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New here? Watch how it works")
                Button { dismissed = true } label: {
                    Image(systemName: "xmark").foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide this tip")
            }
            .padding(.leading, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
            .sheet(isPresented: $showVideo) {
                NavigationStack {
                    HowToView()
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { showVideo = false } } }
                }
            }
        }
    }
}
