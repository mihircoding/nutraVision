//
// Meta glasses camera on DAT SDK 1.2: live frames, Vision food-barcode detection, and photo capture that
// falls back to the latest frame after 3 s. SDK calls mirror Meta's CameraAccess sample (CameraViewModel.swift).
//

#if canImport(MWDATCore)
import MWDATCamera
import MWDATCore
import Observation
import UIKit
import Vision

@Observable
@MainActor
final class GlassesSession: CameraSource {
    private(set) var latestFrame: UIImage? = nil
    var onBarcode: ((String) -> Bool)? = nil
    /// Called once when the session or stream stops after `start()` succeeded (glasses folded, off or out of range),
    /// with the SDK's reason when it gave one (see `GlassesErrorText`).
    var onDisconnect: ((String?) -> Void)? = nil

    // Made up front: AutoDeviceSelector fills in from devicesStream() asynchronously, so one created
    // right before createSession can still be empty (Meta AGENTS.md; the CameraAccess sample does the same).
    private let deviceSelector = AutoDeviceSelector(wearables: Wearables.shared)
    private let tokens = ListenerTokenBag()
    private var session: DeviceSession? = nil
    private var camera: MWDATCamera.Camera? = nil
    private var isLive = false
    private var isStarting = false
    /// Bumped by stop(); a start() that sees it change after an await has been cancelled.
    private var generation = 0
    private var streamWasUp = false
    /// The last session or stream error the SDK reported, in words; explains a stop it doesn't otherwise explain.
    private var lastError: String? = nil
    /// The session reported that the glasses' Meta app needs an update (a one-shot error event).
    private var updateRequired = false
    private var visionBusy = false
    private var lastVisionAt = Date.distantPast
    private var barcodes = BarcodeDebounce()
    private var photoWaiter: CheckedContinuation<UIImage?, Never>? = nil
    private var photoTimeout: Task<Void, Never>? = nil

    func start() async throws {
        guard session == nil, !isStarting else { return }  // already running or starting
        isStarting = true
        let ticket = generation
        defer { if ticket == generation { isStarting = false } }  // after stop(), a newer start() may own the flag
        let wearables = Wearables.shared
        // Pairing the glasses with the phone isn't enough: NutraVision itself must be approved in Meta AI.
        guard wearables.registrationState == .registered else { throw CameraSourceError.glassesNotRegistered }

        // The check throws when no glasses are on the link, so an error means "not connected", not "denied".
        var permission = try? await wearables.checkPermissionStatus(.camera)
        guard ticket == generation else { throw CancellationError() }
        if permission == .denied {
            permission = try? await wearables.requestPermission(.camera)  // switches to Meta AI and back
            guard ticket == generation else { throw CancellationError() }
        }
        guard permission != nil else { throw CameraSourceError.glassesNotConnected }
        guard permission == .granted else { throw CameraSourceError.glassesCameraDenied }

        let newSession: DeviceSession
        do {
            newSession = try wearables.createSession(deviceSelector: deviceSelector)
        } catch .notRegistered {
            throw CameraSourceError.glassesNotRegistered
        } catch .noEligibleDevice, .dwaUnavailable {
            throw CameraSourceError.glassesNotConnected
        } catch .datAppOnTheGlassesUpdateRequired {
            throw CameraSourceError.glassesAppUpdateRequired
        } catch {
            throw CameraSourceError.glassesSessionFailed(GlassesErrorText.reason(error))
        }
        session = newSession
        lastError = nil
        updateRequired = false
        // Subscribe before start() so no transition is missed. The errors explain a stop that the state alone doesn't.
        newSession.statePublisher.listen { [weak self] state in
            Task { @MainActor in self?.sessionStateChanged(state) }
        }.store(in: tokens)
        newSession.errorPublisher.listen { [weak self] error in
            guard error != .dwaOutOfStuRange else { return }  // a nonblocking compatibility warning, not a failure
            Task { @MainActor in
                if error == .datAppOnTheGlassesUpdateRequired { self?.updateRequired = true }
                self?.lastError = GlassesErrorText.reason(error)
            }
        }.store(in: tokens)
        do {
            try newSession.start()
        } catch .datAppOnTheGlassesUpdateRequired {
            stop()
            throw CameraSourceError.glassesAppUpdateRequired
        } catch {
            stop()
            throw CameraSourceError.glassesSessionFailed(GlassesErrorText.reason(error))
        }

        // addCamera needs a started session; a failed start ends in .stopped.
        let deadline = Date().addingTimeInterval(15)
        while newSession.state != .started, newSession.state != .stopped, ticket == generation, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard ticket == generation else { throw CancellationError() }  // stop() already ended newSession
        let config = StreamConfiguration(videoCodec: .raw, resolution: .low, frameRate: 15)
        guard newSession.state == .started else {
            if updateRequired { stop(); throw CameraSourceError.glassesAppUpdateRequired }
            let reason = lastError ?? (newSession.state == .stopped
                ? "the glasses ended the session. Close other apps using your glasses, then try again."
                : "the glasses didn't respond in 15 seconds. Try again.")
            stop()
            throw CameraSourceError.glassesSessionFailed(reason)
        }
        guard let newCamera = try? newSession.addCamera(config: config) else {
            stop()
            throw CameraSourceError.glassesSessionFailed("the camera couldn't be added. Try again.")
        }
        camera = newCamera

        let stream = newCamera.stream
        stream.statePublisher.listen { [weak self] state in
            Task { @MainActor in self?.streamStateChanged(state) }
        }.store(in: tokens)
        stream.videoFramePublisher.listen { [weak self] frame in
            guard let image = frame.makeUIImage() else { return }
            Task { @MainActor in self?.frameArrived(image) }
        }.store(in: tokens)
        stream.photoDataPublisher.listen { [weak self] photo in
            let image = UIImage(data: photo.data)
            Task { @MainActor in self?.finishCapture(image ?? self?.latestFrame) }
        }.store(in: tokens)
        stream.errorPublisher.listen { [weak self] error in
            if case .photoCaptureFailed = error {
                Task { @MainActor in self?.finishCapture(self?.latestFrame) }
            } else {  // the stream stops next; keep why for onDisconnect
                Task { @MainActor in self?.lastError = GlassesErrorText.reason(error) }
            }
        }.store(in: tokens)
        stream.start()
        isLive = true
    }

    func stop() {
        generation += 1  // cancels a start() in progress
        isStarting = false
        isLive = false
        streamWasUp = false
        tokens.clear()
        session?.stop()  // cascades to the camera and its stream
        session = nil
        camera = nil
        latestFrame = nil
        finishCapture(nil)
    }

    /// Asks the glasses for a full-size JPEG; falls back to the latest frame if none arrives within 3 s.
    func capturePhoto() async -> UIImage? {
        guard let stream = camera?.stream, photoWaiter == nil else { return latestFrame }
        return await withCheckedContinuation { continuation in
            photoWaiter = continuation
            guard stream.capturePhoto(format: .jpeg) else {
                finishCapture(latestFrame)  // capture didn't start, so no photo will arrive
                return
            }
            photoTimeout = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                self?.finishCapture(self?.latestFrame)
            }
        }
    }

    private func finishCapture(_ image: UIImage?) {
        photoTimeout?.cancel()
        photoTimeout = nil
        photoWaiter?.resume(returning: image)
        photoWaiter = nil
    }

    private func sessionStateChanged(_ state: DeviceSessionState) {
        if state == .stopped { disconnected() }
    }

    private func streamStateChanged(_ state: StreamState) {
        guard isLive else { return }
        // A stream is born .stopped; only a stop after it came up means the camera went away.
        if state != .stopped {
            streamWasUp = true
        } else if streamWasUp {
            disconnected()
        }
    }

    private func disconnected() {
        guard isLive else { return }  // failures during start() are thrown, not reported here
        let reason = lastError
        stop()
        onDisconnect?(reason)
    }

    private func frameArrived(_ image: UIImage) {
        guard isLive else { return }
        latestFrame = image
        let now = Date()
        guard !visionBusy, now.timeIntervalSince(lastVisionAt) >= 0.35, let cgImage = image.cgImage else { return }
        visionBusy = true
        lastVisionAt = now
        Task.detached(priority: .userInitiated) { [weak self] in
            let payload = detectBarcode(in: cgImage)
            await self?.barcodeScanned(payload)
        }
    }

    private func barcodeScanned(_ payload: String?) {
        visionBusy = false
        guard isLive, let payload, barcodes.isNew(payload) else { return }
        if onBarcode?(payload) == false { barcodes.forget(payload) }
    }
}

/// The SDK's session and stream errors as a reason plus what to do, for "Couldn't start the glasses camera: …".
enum GlassesErrorText {
    static func reason(_ error: DeviceSessionError) -> String {
        switch error {
        case .noEligibleDevice, .dwaUnavailable:
            return "Meta AI can't reach your glasses. Unfold them and check Meta AI shows them as connected, then try again."
        case .notRegistered:
            return "NutraVision isn't approved in Meta AI. Tap Glasses setup."
        case .deviceNotWorn:
            return "you're not wearing your glasses. Put them on, then try again."
        case .thermalCritical, .thermalEmergency:
            return "your glasses are too hot. Let them cool down, then try again."
        case .batteryCritical, .peakPowerShutdown:
            return "your glasses' battery is too low. Charge them, then try again."
        case .datAppOnTheGlassesUpdateRequired:
            return "Meta AI needs to update the app on your glasses. Open Meta AI, install the update, then try again."
        case .insufficientSDKVersion:
            return "this version of NutraVision is too old for your glasses' software. Update NutraVision."
        default:
            return error.description
        }
    }

    static func reason(_ error: StreamError) -> String {
        switch error {
        case .deviceNotConnected:
            return "your iPhone couldn't join the glasses' Wi-Fi. Try again, and tap Join if iOS asks to join the glasses' network."
        case .localNetworkPermissionDenied:
            return "Local Network is off for NutraVision. Turn it on in Settings › Privacy & Security › Local Network, then try again."
        case .permissionDenied:
            return "the glasses camera isn't allowed for NutraVision. Tap Glasses setup."
        case .hingesClosed:  // also reported when they're taken off
            return "your glasses were folded or taken off. Unfold them and put them on, then try again."
        case .thermalHot:
            return "your glasses are too hot. Let them cool down, then try again."
        case .batteryLow, .peakPowerLimit:
            return "your glasses' battery is too low. Charge them, then try again."
        case .videoStreamingError:  // the glasses ended the stream: another app, a blocked camera light, inactivity...
            return "the glasses stopped the camera. Close other apps using your glasses, make sure nothing covers the camera or its light, then try again."
        case .timeout:
            return "the glasses didn't respond. Try again."
        default:
            return error.description
        }
    }
}

/// First food barcode (EAN-8/13, UPC-E, Code 128) in the image. Synchronous; run it off the main thread.
private func detectBarcode(in image: CGImage) -> String? {
    let request = VNDetectBarcodesRequest()
    request.symbologies = [.ean8, .ean13, .upce, .code128]
    try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
    return request.results?.lazy.compactMap(\.payloadStringValue).first(where: { !$0.isEmpty })
}
#endif
