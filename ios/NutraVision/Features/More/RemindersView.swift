import NutraCore
import SwiftUI
import UserNotifications

/// Daily local notifications to log a meal or take a reading. Nothing leaves the device.
enum DailyReminder: String, CaseIterable {
    case breakfast, lunch, dinner, bloodPressure, bloodSugar, weight

    static let meals: [DailyReminder] = [.breakfast, .lunch, .dinner]
    static let readings: [DailyReminder] = [.bloodPressure, .bloodSugar, .weight]

    var title: String {
        switch self {
        case .breakfast: return Meal.breakfast.title
        case .lunch: return Meal.lunch.title
        case .dinner: return Meal.dinner.title
        case .bloodPressure: return "Blood pressure"
        case .bloodSugar: return "Blood sugar"
        case .weight: return "Weight"
        }
    }

    var defaultMinutes: Int {
        switch self {
        case .breakfast: return 8 * 60 + 30
        case .lunch: return 12 * 60 + 30
        case .dinner: return 19 * 60
        case .bloodPressure, .weight: return 7 * 60 + 30
        case .bloodSugar: return 7 * 60
        }
    }

    /// A reading's name stays out of it: notifications show on the lock screen, for anyone to read.
    private var text: (title: String, body: String) {
        Self.meals.contains(self)
            ? ("Time to log \(title.lowercased())", "A quick entry keeps your day on track.")
            : ("Time for a reading", "Open NutraVision to log it.")
    }

    var enabledKey: String { "reminder.\(rawValue).on" }
    var minutesKey: String { "reminder.\(rawValue).minutes" }
    private var id: String { "reminder.\(rawValue)" }

    /// Replaces the pending reminder with one at `minutes` past midnight, or removes it.
    func schedule(on: Bool, minutes: Int) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard on else { return }
        let content = UNMutableNotificationContent()
        content.title = text.title
        content.body = text.body
        content.sound = .default
        var when = DateComponents()
        when.hour = minutes / 60
        when.minute = minutes % 60
        let request = UNNotificationRequest(identifier: id, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        try? await center.add(request)
    }

    private static func recheckId(_ kind: VitalKind) -> String { "recheck.\(kind.rawValue)" }

    /// One reminder to measure again, after a dangerous reading. False when notifications are off.
    static func scheduleRecheck(_ kind: VitalKind, minutes: Int) async -> Bool {
        guard await requestPermission() else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Time to check again"
        content.body = "Take another reading and log it in NutraVision."
        content.userInfo = ["setAt": Date().timeIntervalSince1970]
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes) * 60, repeats: false)
        let request = UNNotificationRequest(identifier: recheckId(kind), content: content, trigger: trigger)
        return (try? await UNUserNotificationCenter.current().add(request)) != nil
    }

    /// A new reading is fine, so the reminder has done its job. One taken before it was set changes nothing.
    static func cancelRecheck(_ kind: VitalKind, measuredAt: Date) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().first { $0.identifier == recheckId(kind) }
        guard let setAt = pending?.content.userInfo["setAt"] as? Double, measuredAt.timeIntervalSince1970 > setAt else { return }
        center.removePendingNotificationRequests(withIdentifiers: [recheckId(kind)])
    }

    /// Turns every reminder off, for when the user signs out or deletes the account.
    static func removeAll() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: allCases.map(\.id)
            + [VitalKind.bloodPressure, .glucose].map(recheckId))
        for reminder in allCases {
            UserDefaults.standard.removeObject(forKey: reminder.enabledKey)
            UserDefaults.standard.removeObject(forKey: reminder.minutesKey)
        }
        FastingReminder.removeAll()
    }

    /// Asks once; later calls just report the current answer.
    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        default: return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
    }
}

/// Shows a reminder that comes while the app is open; iOS drops it otherwise.
final class ForegroundReminders: NSObject, UNUserNotificationCenterDelegate {
    @MainActor static let shared = ForegroundReminders()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

struct RemindersView: View {
    @State private var denied = false

    var body: some View {
        Form {
            Section("Meals") {
                ForEach(DailyReminder.meals, id: \.self) { ReminderRow(reminder: $0, onDenied: { denied = true }) }
            }
            Section {
                ForEach(DailyReminder.readings, id: \.self) { ReminderRow(reminder: $0, onDenied: { denied = true }) }
            } header: {
                Text("Readings")
            } footer: {
                Text("Reminders come every day at the time you choose, whether or not you've already logged. Reading reminders don't say which reading, because others may see your lock screen.")
            }
            if denied {
                Section {
                    Text("Notifications are off for NutraVision. Turn them on in Settings to get reminders.")
                        .font(.footnote).foregroundStyle(Theme.bad)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            }
        }
        .navigationTitle("Reminders")
        // Notifications were turned off in Settings after a reminder was switched on: say why none comes.
        .task {
            guard DailyReminder.allCases.contains(where: { UserDefaults.standard.bool(forKey: $0.enabledKey) })
            else { return }
            denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }
    }
}

private struct ReminderRow: View {
    let reminder: DailyReminder
    let onDenied: () -> Void
    @AppStorage private var on: Bool
    @AppStorage private var minutes: Int

    init(reminder: DailyReminder, onDenied: @escaping () -> Void) {
        self.reminder = reminder
        self.onDenied = onDenied
        _on = AppStorage(wrappedValue: false, reminder.enabledKey)
        _minutes = AppStorage(wrappedValue: reminder.defaultMinutes, reminder.minutesKey)
    }

    /// The stored minutes as a time of day, for the picker.
    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        }
    }

    var body: some View {
        Toggle(reminder.title, isOn: $on)
            .onChange(of: on) { _, isOn in
                Task {
                    if isOn, !(await DailyReminder.requestPermission()) {
                        on = false
                        onDenied()
                        return
                    }
                    await reminder.schedule(on: isOn, minutes: minutes)
                }
            }
        if on {
            DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                .onChange(of: minutes) { _, value in Task { await reminder.schedule(on: true, minutes: value) } }
        }
    }
}
