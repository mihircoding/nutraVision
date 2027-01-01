import SwiftUI

/// Whether the user has agreed to photos of food and menus being sent to a third-party AI (App Review 5.1.2).
/// Asked before the first scan after signing in; signing out forgets the answer.
enum AIConsent {
    static let key = "consent.aiFoodPhotos"
}

/// Explains where a photo goes before the first scan, and asks to continue.
struct AIConsentView: View {
    var onContinue: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 56)).foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            Text("Food recognition uses AI").font(.title2.bold()).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 12) {
                Label("Photos you scan, of food or of a restaurant menu, are sent to Claude, an AI model made by Anthropic, to identify the food and estimate nutrition.",
                      systemImage: "paperplane")
                Label("Only the photo is sent: not your name, diary or health details. How a menu fits you is worked out on this iPhone.", systemImage: "lock")
                Label("NutraVision doesn't keep your photos. Anthropic normally deletes them within 30 days.", systemImage: "trash")
                Label("Estimates can be wrong. Check them before you log.", systemImage: "exclamationmark.triangle")
            }
            .font(.subheadline)
            Link("Privacy policy", destination: AppLinks.privacyPolicy).font(.subheadline)
            Spacer()
            Button {
                onContinue()
            } label: {
                Text("Continue").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent).controlSize(.large)
            Button("Not now", action: onCancel)
        }
        .padding(24)
    }
}
