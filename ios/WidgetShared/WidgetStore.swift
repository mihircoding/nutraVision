import Foundation
import NutraCore
import WidgetKit

/// The one file the app and its widgets share, in their App Group. Without the group (a build signed without it) there
/// is no file: the app works as usual and the widgets say "Open NutraVision".
enum WidgetStore {
    private static var file: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String, group.hasPrefix("group.") else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent("widget.json")
    }

    static func load() -> WidgetSnapshot? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Readable once the phone was unlocked after a restart, or a Lock Screen widget would have nothing to show.
    static func save(_ snapshot: WidgetSnapshot) {
        guard var file, load() != snapshot else { return }
        do {
            try JSONEncoder().encode(snapshot).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? file.setResourceValues(values)
        } catch {
            try? FileManager.default.removeItem(at: file)  // better nothing than old totals, or someone else's
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
