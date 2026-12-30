#if canImport(MWDATCore)
import SwiftUI

/// More › Glasses: the guided Meta AI setup, plus disconnecting.
struct GlassesSettingsView: View {
    var body: some View {
        GlassesSetupView(showsDisconnect: true)
    }
}
#endif
