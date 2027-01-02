import SwiftUI

/// Whether the user has agreed to photos of food and menus, and what they type about a meal, being sent to a third-party
/// AI (App Review 5.1.2). Asked before the first scan after signing in; signing out forgets the answer.
enum AIConsent {
    /// "consent.aiFoodPhotos" was for photos only: whoever agreed to that is asked again now that text is sent too.
    static let key = "consent.aiFoodPhotosAndText"
}

/// Explains where a photo or a typed meal goes before the first scan, and asks to continue.
struct AIConsentView: View {
    var onContinue: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 56)).foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
                Text("Food recognition uses AI").font(.title2.bold()).multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 12) {
                    Label("Photos you scan, of food or of a restaurant menu, and what you type to describe a meal or a photo are sent to Claude, an AI model made by Anthropic, to identify the food and estimate nutrition.",
                          systemImage: "paperplane")
                    Label("The app adds nothing about you: not your name, diary or health details. Please don't type them either. How a menu fits you is worked out on this iPhone.",
                          systemImage: "lock")
                    Label("NutraVision doesn't keep your photos or what you typed, only the foods you add to your diary. Anthropic normally deletes them within 30 days.",
                          systemImage: "trash")
                    Label("Estimates can be wrong. Check them before you log.", systemImage: "exclamationmark.triangle")
                }
                .font(.subheadline)
                Link("Privacy policy", destination: AppLinks.privacyPolicy).font(.subheadline)
            }
            .padding(24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button {
                    onContinue()
                } label: {
                    Text("Continue").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).tint(Theme.accent).controlSize(.large)
                Button("Not now", action: onCancel)
            }
            .padding(.horizontal, 24).padding(.vertical, 12)
            .background(.bar)
        }
    }
}
