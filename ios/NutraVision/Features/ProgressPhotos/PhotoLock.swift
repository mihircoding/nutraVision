import Foundation
import LocalAuthentication
import Observation
import SwiftUI

/// The optional Face ID, Touch ID or passcode lock of one person's progress photos. A new one is made each time the screen
/// opens, so leaving the screen locks it again.
@Observable
@MainActor
final class PhotoLock {
    nonisolated static func key(_ userId: UUID) -> String { "progressPhotos.lock.\(userId.uuidString)" }

    private let userId: UUID
    private(set) var isOn: Bool
    private(set) var isLocked: Bool
    private(set) var error: String?
    private(set) var asking = false

    init(userId: UUID) {
        self.userId = userId
        let on = UserDefaults.standard.bool(forKey: Self.key(userId))
        isOn = on
        isLocked = on
    }

    func relock() { if isOn { isLocked = true } }

    func unlock() async {
        if await confirm("Show your progress photos") { isLocked = false }
    }

    /// Asks either way: on, to be sure the person can get back in; off, because it takes the protection away.
    func set(_ on: Bool) async {
        guard on != isOn, await confirm(on ? "Lock your progress photos" : "Turn off the lock for your progress photos") else { return }
        isOn = on
        UserDefaults.standard.set(on, forKey: Self.key(userId))
    }

    private func confirm(_ reason: String) async -> Bool {
        guard !asking else { return false }
        asking = true
        defer { asking = false }
        let context = LAContext()
        do {
            // Falls back to the iPhone's passcode, so an injured finger or a mask doesn't shut anyone out.
            let passed = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
            error = nil
            return passed
        } catch let failure as LAError {
            switch failure.code {
            case .userCancel, .appCancel, .systemCancel: error = nil
            case .passcodeNotSet: error = "Set a passcode for this iPhone in Settings first."
            default: error = failure.localizedDescription
            }
            return false
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }
}

/// Covers photos while they're locked, and in the app switcher even when they aren't.
private struct PhotoCover: ViewModifier {
    let lock: PhotoLock
    @Environment(\.scenePhase) private var scenePhase

    private var hidden: Bool { lock.isLocked || scenePhase != .active }

    func body(content: Content) -> some View {
        content
            .opacity(hidden ? 0 : 1)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            .overlay {
                if lock.isLocked {
                    VStack(spacing: 12) {
                        Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.secondary).accessibilityHidden(true)
                        Text("Your photos are locked").font(.headline)
                        if let error = lock.error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
                        Button("Unlock") { Task { await lock.unlock() } }
                            .buttonStyle(.borderedProminent).tint(Theme.accent).disabled(lock.asking)
                    }
                    .multilineTextAlignment(.center)
                    .padding()
                }
            }
            .onChange(of: scenePhase) { _, phase in if phase == .background { lock.relock() } }
    }
}

extension View {
    func covered(by lock: PhotoLock) -> some View { modifier(PhotoCover(lock: lock)) }
}
