//
// The app's one URL handler: Meta AI app callbacks (same pattern as Meta’s CameraAccess sample)
// Supabase password-reset links, and the widgets' links to the add screens. One handler, so each URL is routed exactly once.
// Without the Meta SDK (docs/GLASSES.md) it handles all but the first.
//

#if canImport(MWDATCore)
import MWDATCore
#endif
import NutraCore
import SwiftUI

struct RegistrationView: View {
    #if canImport(MWDATCore)
    let viewModel: WearablesViewModel
    #endif
    /// Passed in: this view sits in an overlay, outside the `.environment(app)` it is attached next to.
    let app: AppModel

    var body: some View {
        // A real (invisible, untouchable) view: handlers on EmptyView aren't guaranteed to be installed.
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onOpenURL { url in
                if Backend.isPasswordResetLink(url) {
                    Task { await app.openPasswordResetLink(url) }
                    return
                }
                if let link = AddLink(url) {
                    AddRequests.shared.open(link)
                    return
                }
                #if canImport(MWDATCore)
                guard
                    let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
                    components.queryItems?.contains(where: { $0.name == "metaWearablesAction" }) == true
                else { return }
                Task {
                    do {
                        // Finishes an approval NutraVision started. One started from inside Meta AI (the user
                        // picked NutraVision there) arrives as a request; going ahead is what they asked for.
                        _ = try await Wearables.shared.handleUrl(url) { request in
                            Task {
                                do { try await request.continueRegistration() } catch {
                                    await MainActor.run {
                                        viewModel.presentError("Couldn't finish connecting to Meta AI (\(error.localizedDescription)). Try Glasses setup again.")
                                    }
                                }
                            }
                        }
                    } catch {
                        viewModel.presentError("Meta AI's reply couldn't be read (\(error.localizedDescription)). Try Glasses setup again.")
                    }
                }
                #endif
            }
    }
}
