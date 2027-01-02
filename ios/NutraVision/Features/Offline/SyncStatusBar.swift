import NutraCore
import SwiftUI

/// A line that appears only when there is something to say: no connection, entries waiting, or entries that failed.
/// Tapping it opens the list.
struct SyncStatusBar: View {
    @State private var showList = false
    private var sync: DiarySync { .shared }

    private var line: (text: String, symbol: String, color: Color)? {
        let failed = sync.failed.count, waiting = sync.waiting.count
        if failed > 0 {
            return ("\(failed == 1 ? "1 change" : "\(failed) changes") couldn't be saved to your account", "exclamationmark.triangle.fill", Theme.bad)
        }
        let waitingText = waiting == 1 ? "1 change waiting to sync" : "\(waiting) changes waiting to sync"
        if !sync.isConnected {
            return ("No connection. Showing what's saved on this iPhone.\(waiting == 0 ? "" : " \(waitingText).")", "wifi.slash", .secondary)
        }
        // While it's being sent there's nothing to worry about.
        return waiting == 0 || sync.isSending ? nil : (waitingText, "arrow.triangle.2.circlepath", .secondary)
    }

    var body: some View {
        // Not on `line`: the list must stay open when its last entry has synced.
        ZStack {
            if let line {
                Button { showList = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: line.symbol).foregroundStyle(line.color).accessibilityHidden(true)
                        Text(line.text).font(.footnote).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(.bar)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sync-status")
                .accessibilityHint("Shows what is waiting to sync")
            }
        }
        .sheet(isPresented: $showList) {
            NavigationStack {
                SyncStatusView()
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showList = false } } }
            }
        }
    }
}
