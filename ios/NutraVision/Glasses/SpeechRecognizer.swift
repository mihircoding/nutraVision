//
// Continuous voice commands with Apple Speech (on-device when supported) and AVAudioEngine. Over Bluetooth HFP the
// glasses mic and speakers are used. One recognition task per utterance: a short silence ends it, and a new task
// starts after each final result or error until pause() or stop(). The microphone stays on in between, so words said
// while one task ends and the next starts aren't lost.
//

import AVFoundation
import NutraCore
import Speech
import UIKit

enum SpeechError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Speech recognition isn't available right now." }
}

/// Hands microphone audio to the current recognition task, on the audio thread. Between tasks it keeps the newest
/// few seconds for the next one.
private final class AudioFeed: @unchecked Sendable {  // everything is behind `lock`
    private let lock = NSLock()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var kept: [AVAudioPCMBuffer] = []
    private var keeping = false

    func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        if let request {
            request.append(buffer)
        } else if keeping {
            kept.append(buffer)
            let frames = Double(buffer.frameLength)
            if frames > 0, Double(kept.count) * frames > 3 * buffer.format.sampleRate { kept.removeFirst() }
        }
    }

    /// Starts feeding `next`, beginning with what was kept.
    func feed(_ next: SFSpeechAudioBufferRecognitionRequest) {
        lock.lock()
        defer { lock.unlock() }
        for buffer in kept { next.append(buffer) }
        kept = []
        request = next
    }

    func keep() {
        lock.lock()
        defer { lock.unlock() }
        request = nil
        keeping = true
    }

    /// Forgets what was kept and ignores new audio until the next `feed` or `keep`.
    func drop() {
        lock.lock()
        defer { lock.unlock() }
        request = nil
        kept = []
        keeping = false
    }
}

@MainActor
final class SpeechRecognizer {
    /// The current utterance as it is being recognized.
    var onPartial: ((String) -> Void)?
    /// A call, Siri or an alarm took the audio; whatever the app was saying has stopped.
    var onInterrupted: (() -> Void)?
    /// Recognition keeps failing at once (e.g. Siri and Dictation are off), so nothing is being heard.
    var onNotWorking: (() -> Void)?
    /// Listening started again after `onNotWorking`, e.g. once a phone call ended.
    var onWorking: (() -> Void)?
    /// The microphone in use changed (or listening just started): its name, and whether it's the glasses'.
    var onMic: ((_ name: String, _ isGlasses: Bool) -> Void)?

    // ponytail: the command words are English, so the recognizer is English whatever the device language.
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var engine = AVAudioEngine()
    /// The audio route changed: an engine made before can report the old format, and a tap with that crashes.
    private var engineIsStale = false
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var onFinal: (([String]) -> Void)?
    private let feed = AudioFeed()
    /// The glasses' names in Meta AI; nil when scanning with the phone, where iOS picks the microphone.
    private var glassesNames: [String]?
    private var lastSelected = Date.distantPast
    /// The microphone the engine was started with.
    private var engineMic: String?
    private var renewal: Task<Void, Never>?
    private var tapInstalled = false
    private var listening = false
    private var paused = false
    /// Bumped whenever a task ends; callbacks from older tasks are dropped.
    private var generation = 0
    private var silenceTimer: Task<Void, Never>?
    private var retry: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var taskStarted = Date.distantPast
    /// The current task's newest words. Apple's final result can come back empty, or never, after words were heard.
    private var lastPartial = ""
    /// Silence ended the current utterance; only its final result is still to come.
    private var utteranceEnded = false
    /// Tasks in a row that failed within two seconds. Hearing nothing also ends in an error, but takes longer.
    private var quickFailures = 0
    /// Attempts in a row, a second apart, in which listening couldn't even start.
    private var startFailures = 0
    /// Recognition on the iPhone kept failing (its speech model can be missing or still downloading), so Apple's servers do it.
    private var onDeviceFailed = false
    /// When the current utterance's first words were heard.
    private var firstWords: Date?
    /// Background talk or a TV never leaves a silence, so an utterance also ends this long after its first words.
    private static let longestUtterance: TimeInterval = 6
    // ponytail: fixed end-of-utterance silence; tune on device if commands get cut off or feel slow.
    private static let silence: Duration = .seconds(1)
    /// For a whole command that saves nothing, e.g. "scan this".
    private static let shortSilence: Duration = .milliseconds(600)

    /// Asks for speech recognition, then microphone access; true when both are granted.
    nonisolated static func requestAuthorization() async -> Bool {
        let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in done.resume(returning: status == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// Starts listening; `onFinal` gets the guesses for each finished utterance, best first, on the main actor.
    /// With `glassesNames` (empty is fine) the glasses' microphone is preferred over any other.
    func start(glassesNames: [String]?, onFinal: @escaping ([String]) -> Void) throws {
        endTask()
        stopAudio()
        self.glassesNames = glassesNames
        lastSelected = .distantPast
        try setCategory()
        try AVAudioSession.sharedInstance().setActive(true)
        self.onFinal = onFinal
        listening = true
        paused = false
        quickFailures = 0
        startFailures = 0
        onDeviceFailed = false
        if observers.isEmpty { observe() }
        do {
            try beginTask()
        } catch {
            // Usually transient right at the start (the recognizer warming up, or the glasses' Bluetooth
            // audio route still coming up with no input format yet). Keep listening and retry every second,
            // as a failure later in the session does, instead of leaving voice commands off for good.
            endTask()
            restart(after: .seconds(1))
        }
    }

    /// Waits, at most 3 s, until the glasses' microphone has been in use for half a second. Meta says Bluetooth audio
    /// must be up before the glasses' camera starts, or the route can fail without an error.
    func waitForGlassesMic() async {
        var steady = 0
        for _ in 0..<30 {
            let ready = engine.isRunning && !engineIsStale && currentMic.map { isGlasses($0) } == true
            steady = ready ? steady + 1 : 0
            if steady == 5 { return }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// Stops hearing (while the app speaks). The microphone stays on: over Bluetooth it takes a moment to come back,
    /// which would cut off the answer.
    func pause() {
        paused = true
        endTask()
        feed.drop()
    }

    func resume() {
        guard listening, paused else { return }
        paused = false
        restart(after: .zero)
    }

    func stop() {
        listening = false
        paused = false
        onFinal = nil
        endTask()
        stopAudio()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func setCategory() throws {
        // .allowBluetooth is HFP (renamed .allowBluetoothHFP in the iOS 26 SDK): glasses mic and speakers.
        try AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth, .defaultToSpeaker])
    }

    private func observe() {
        let center = NotificationCenter.default
        // The engine stops itself when the audio route changes (AirPods, or the glasses' HFP link coming up).
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let reason = raw.flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
            let deviceChanged = reason == .newDeviceAvailable || reason == .oldDeviceUnavailable
            Task { @MainActor in self?.routeChanged(deviceChanged: deviceChanged) }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            let changed = (note.object as? AVAudioEngine).map(ObjectIdentifier.init)
            Task { @MainActor in
                guard let self, changed == ObjectIdentifier(self.engine) else { return }  // not another part of the app's
                self.audioChanged()
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let began = raw.flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .began
            Task { @MainActor in
                if began { self?.interrupted() } else { self?.audioChanged() }
            }
        })
        // iOS restarted its audio service, which forgets the category and breaks the engine.
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.listening else { return }
                try? self.setCategory()
                self.audioChanged()
            }
        })
        // iOS doesn't always say that an interruption ended, e.g. after leaving the app for a call.
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.audioChanged() }
        })
    }

    private func interrupted() {
        guard listening else { return }
        engineIsStale = true
        endTask()  // starts again when the interruption ends or the app is active again
        stopAudio()
        onInterrupted?()
    }

    private var currentMic: AVAudioSessionPortDescription? { AVAudioSession.sharedInstance().currentRoute.inputs.first }

    private func isGlasses(_ port: AVAudioSessionPortDescription) -> Bool {
        port.portType == .bluetoothHFP && GlassesMic.matches(port.portName, deviceNames: glassesNames ?? [])
    }

    private func reportMic() {
        guard let mic = currentMic else { return }
        onMic?(mic.portType == .builtInMic ? "iPhone" : mic.portName, isGlasses(mic))
    }

    /// Asks iOS for the glasses' microphone, or it may use AirPods that connected later. Without one, iOS's own choice
    /// stands. Asking changes the route, which leads back here: so only when needed, and at most every 5 s.
    private func selectGlassesMic() {
        let session = AVAudioSession.sharedInstance()
        guard glassesNames != nil, let mic = session.availableInputs?.first(where: { isGlasses($0) }) else { return }
        if session.preferredInput?.uid == mic.uid {
            guard currentMic?.uid != mic.uid, Date().timeIntervalSince(lastSelected) > 5 else { return }
        }
        lastSelected = Date()
        try? session.setPreferredInput(mic)
    }

    private func routeChanged(deviceChanged: Bool) {
        guard listening else { return }
        reportMic()
        if deviceChanged { selectGlassesMic() }
        if deviceChanged || currentMic?.uid != engineMic { audioChanged() }
    }

    private func audioChanged() {
        guard listening else { return }
        engineIsStale = true
        guard !paused else { return }  // resume() starts a new engine
        endTask()
        stopAudio()
        restart(after: .milliseconds(300))
    }

    /// Turns the microphone on, unless it still is.
    private func startAudio() throws {
        guard engineIsStale || !tapInstalled || !engine.isRunning else { return }
        stopAudio()
        try AVAudioSession.sharedInstance().setActive(true)  // an interruption turns it off
        selectGlassesMic()
        if engineIsStale {
            engine = AVAudioEngine()
            engineIsStale = false
        }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        // A zero format (no input route), or one that no longer matches the microphone, would crash installTap.
        guard format.sampleRate > 0, format.channelCount > 0,
              format.sampleRate == input.inputFormat(forBus: 0).sampleRate else {
            engineIsStale = true
            throw SpeechError.unavailable
        }
        // @Sendable: this runs off the main thread, so it must not inherit main-actor isolation.
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { @Sendable [feed] (buffer, _) in
            feed.append(buffer)
        }
        tapInstalled = true
        engine.prepare()
        do {
            try engine.start()
        } catch {
            stopAudio()
            throw error
        }
        engineMic = currentMic?.uid
        reportMic()
    }

    private func beginTask() throws {
        guard let recognizer, recognizer.isAvailable else { throw SpeechError.unavailable }
        try startAudio()

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition && !onDeviceFailed
        request.contextualStrings = VoiceCommand.phrases
        feed.feed(request)

        let ticket = generation
        self.request = request
        taskStarted = Date()
        task = recognizer.recognitionTask(with: request) { @Sendable [weak self] (result, error) in
            let best = result?.bestTranscription.formattedString ?? ""
            let texts = best.isEmpty ? [] : [best] + (result?.transcriptions.map(\.formattedString) ?? [])
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in self?.received(ticket, texts: texts, isFinal: isFinal, failed: failed) }
        }
        // Apple's servers stop a task after a minute, maybe in the middle of a command: renew it in a quiet moment.
        renewal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(50))
            guard let self, !Task.isCancelled, ticket == self.generation, self.lastPartial.isEmpty else { return }
            self.endTask()
            self.restart(after: .zero)
        }
    }

    private func received(_ ticket: Int, texts: [String], isFinal: Bool, failed: Bool) {
        guard ticket == generation else { return }  // from a task that already ended
        if !isFinal && !failed {
            if let text = texts.first {
                quickFailures = 0
                let isNew = text != lastPartial
                let started = firstWords ?? Date()
                firstWords = started
                lastPartial = text
                if isNew {  // the same words again aren't more speech
                    onPartial?(text)
                    if !utteranceEnded {
                        let silence = VoiceCommand.isComplete(text) ? Self.shortSilence : Self.silence
                        let left = Self.longestUtterance - Date().timeIntervalSince(started)
                        endUtterance(after: min(silence, .seconds(max(0, left))))
                    }
                }
            }
            return
        }
        let finished = isFinal || utteranceEnded
        // The last partial counts as a guess too: a "don't" that the final result dropped still stops a save.
        let words = lastPartial.isEmpty ? texts : texts + [lastPartial]
        endTask()  // clears both
        quickFailures = failed && words.isEmpty && Date().timeIntervalSince(taskStarted) < 2 ? quickFailures + 1 : 0
        if quickFailures == 3 { onDeviceFailed = true }
        if quickFailures == 5 { onNotWorking?() }
        if finished, !words.isEmpty { onFinal?(words) }
        // onFinal may have paused (the app is about to speak) or stopped listening.
        if listening, !paused { restart(after: isFinal ? .zero : .milliseconds(500)) }  // errors: no hot loop
    }

    /// After `silence` with no new words, ends the audio so the recognizer sends the final result. If none comes, the
    /// words heard so far count, or a command would be lost and listening would never start again.
    private func endUtterance(after silence: Duration) {
        silenceTimer?.cancel()
        let ticket = generation
        silenceTimer = Task { [weak self] in
            try? await Task.sleep(for: silence)
            guard let self, !Task.isCancelled, ticket == self.generation else { return }
            self.utteranceEnded = true
            self.feed.keep()  // what follows is for the next task
            self.request?.endAudio()
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self.received(ticket, texts: [], isFinal: true, failed: false)
        }
    }

    /// Starts the next task after `delay`; retries every second while that fails (e.g. the mic route is changing).
    private func restart(after delay: Duration) {
        retry?.cancel()
        retry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard let self, !Task.isCancelled, self.listening, !self.paused, self.task == nil else { return }
            do {
                try self.beginTask()
                if self.startFailures >= 15 { self.onWorking?() }
                self.startFailures = 0
            } catch {
                self.startFailures += 1
                if self.startFailures == 15 { self.onNotWorking?() }
                self.restart(after: .seconds(1))
            }
        }
    }

    private func stopAudio() {
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        feed.drop()  // another microphone's audio can have another format
    }

    private func endTask() {
        generation += 1
        lastPartial = ""
        firstWords = nil
        utteranceEnded = false
        silenceTimer?.cancel()
        silenceTimer = nil
        retry?.cancel()
        retry = nil
        renewal?.cancel()
        renewal = nil
        feed.keep()
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
    }
}
