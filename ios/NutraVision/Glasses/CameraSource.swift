//
// What Glasses Mode needs from a camera: live frames, food barcodes and a full-size photo on demand.
// Implemented by GlassesSession (Meta glasses, only with the Meta SDK) and PhoneCameraSession (phone back camera).
//

import UIKit

@MainActor
protocol CameraSource: AnyObject {
    /// Newest glasses frame, or the last phone photo; nil until one arrives.
    var latestFrame: UIImage? { get }
    /// Food barcode payloads (EAN-8/13, UPC-E, Code 128), on the main actor. A code held in view is reported once,
    /// or again while this returns false ("not now").
    var onBarcode: ((String) -> Bool)? { get set }
    /// Throws `CancellationError` if `stop()` is called before it finishes (a user cancel, not a failure:
    /// ignore it). A second call while starting or running does nothing.
    func start() async throws
    func stop()
    /// A full-size still, or nil when the camera isn't running.
    func capturePhoto() async -> UIImage?
}

/// The glasses cases are only thrown by GlassesSession, so never without the Meta SDK (docs/GLASSES.md).
enum CameraSourceError: LocalizedError, Equatable {
    /// NutraVision hasn't been approved in Meta AI (Bluetooth pairing alone isn't enough).
    case glassesNotRegistered
    /// Approved, but Meta AI can't reach the glasses (in the case, folded, off, or out of range).
    case glassesNotConnected
    case glassesCameraDenied
    /// The glasses' own Meta app is too old for this SDK; `WearablesViewModel.openGlassesAppUpdate()` opens the fix.
    case glassesAppUpdateRequired
    /// The glasses were reached but their camera session didn't start; carries the reason and what to do.
    case glassesSessionFailed(String)
    case phoneCameraDenied
    case phoneCameraUnavailable

    var errorDescription: String? {
        switch self {
        case .glassesNotRegistered:
            return "NutraVision isn't approved in Meta AI yet. Tap Glasses setup to connect it."
        case .glassesNotConnected:
            return "Meta AI can't reach your glasses right now. Take them out of the case, unfold them, check Meta AI shows them as connected, then try again."
        case .glassesCameraDenied:
            return "The glasses camera isn't allowed for NutraVision yet. Tap Glasses setup to allow it in Meta AI."
        case .glassesAppUpdateRequired:
            return "Your glasses need an update from Meta AI before NutraVision can use their camera. Tap Update glasses, install it in Meta AI, then come back and tap Try again."
        case .glassesSessionFailed(let reason):
            return "Couldn't start the glasses camera: \(reason)"
        case .phoneCameraDenied: return "Camera access is off — allow it for NutraVision in Settings."
        case .phoneCameraUnavailable: return "No camera is available on this device."
        }
    }

    /// Problems the guided Glasses setup fixes.
    var needsSetup: Bool { self == .glassesNotRegistered || self == .glassesCameraDenied }
}

/// A payload is new unless it was seen in the last 5 s. Every sighting restarts its 5 s, so each code in view
/// is reported once, even with several in frame (detection order isn't stable, so one "last payload" isn't enough).
struct BarcodeDebounce {
    private var lastSeen: [String: Date] = [:]

    mutating func isNew(_ payload: String, at now: Date = Date()) -> Bool {
        lastSeen = lastSeen.filter { now.timeIntervalSince($0.value) < 5 }  // forget stale codes; stays small
        defer { lastSeen[payload] = now }
        return lastSeen[payload] == nil
    }

    mutating func forget(_ payload: String) { lastSeen[payload] = nil }
}
