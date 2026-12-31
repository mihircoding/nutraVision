import SwiftUI

/// The line in a section with nothing to show. It says "none" only once the data has arrived: "No readings" on a
/// slow connection would read as a fact about the patient.
struct EmptyNote: View {
    let text: String
    let loaded: Bool
    let failed: Bool

    init(_ text: String, loaded: Bool, failed: Bool) {
        self.text = text
        self.loaded = loaded
        self.failed = failed
    }

    var body: some View {
        Text(loaded ? text : failed ? "Not loaded" : "Loading…").foregroundStyle(.secondary)
    }
}
