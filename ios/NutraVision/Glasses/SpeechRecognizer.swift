//
// Continuous voice commands with Apple Speech (on-device when supported) and AVAudioEngine. Over Bluetooth HFP the
// glasses mic and speakers are used. One recognition task per utterance: a short silence ends it, and a new task
// starts after each final result or error until pause() or stop().
//

import AVFoundation
import Speech
import UIKit

enum SpeechError: LocalizedError {
    case unavailable

    var errorDescription: String? { "Speech recognition isn't available right now." }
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

    // ponytail: the command words are English, so the recognizer is English whatever the device language.
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var engine = AVAudioEngine()
    /// The audio route changed: an engine made before can report the old format, and a tap with that crashes.
    private var engineIsStale = false
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var onFinal: ((String) -> Void)?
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

    /// Asks for speech recognition, then microphone access; true when both are granted.
    nonisolated static func requestAuthorization() async -> Bool {
        let speech = await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { status in done.resume(returning: status == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }

    /// Starts listening; `onFinal` gets each finished utterance on the main actor.
    func start(onFinal: @escaping (String) -> Void) throws {
        endTask()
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

    /// Stops hearing (while the app speaks) but keeps the audio session.
    func pause() {
        paused = true
        endTask()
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
            guard reason == .newDeviceAvailable || reason == .oldDeviceUnavailable else { return }
            Task { @MainActor in self?.audioChanged() }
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
        onInterrupted?()
    }

    private func audioChanged() {
        guard listening else { return }
        engineIsStale = true
        guard !paused else { return }  // resume() starts a new engine
        endTask()
        restart(after: .milliseconds(300))
    }

    private func beginTask() throws {
        guard let recognizer, recognizer.isAvailable else { throw SpeechError.unavailable }
        try AVAudioSession.sharedInstance().setActive(true)  // an interruption turns it off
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

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition && !onDeviceFailed
        request.contextualStrings = ["scan this", "add it", "skip", "how am I doing", "stop scanning", "don't add it"]
        // @Sendable: both closures run off the main thread, so they must not inherit main-actor isolation.
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { @Sendable (buffer, _) in
            request.append(buffer)
        }
        tapInstalled = true
        engine.prepare()
        do {
            try engine.start()
        } catch {
            endTask()
            throw error
        }

        let ticket = generation
        self.request = request
        taskStarted = Date()
        task = recognizer.recognitionTask(with: request) { @Sendable [weak self] (result, error) in
            let text = result?.bestTranscription.formattedString ?? ""
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            Task { @MainActor in self?.received(ticket, text: text, isFinal: isFinal, failed: failed) }
        }
    }

    private func received(_ ticket: Int, text: String, isFinal: Bool, failed: Bool) {
        guard ticket == generation else { return }  // from a task that already ended
        if !isFinal && !failed {
            if !text.isEmpty {
                quickFailures = 0
                let isNew = text != lastPartial
                let started = firstWords ?? Date()
                firstWords = started
                lastPartial = text
                onPartial?(text)
                if !utteranceEnded, isNew {
                    let left = Self.longestUtterance - Date().timeIntervalSince(started)
                    endUtterance(after: min(Self.silence, .seconds(max(0, left))))
                }
            }
            return
        }
        let finished = isFinal || utteranceEnded
        let words = text.isEmpty ? lastPartial : text
        endTask()  // clears both
        quickFailures = failed && words.isEmpty && Date().timeIntervalSince(taskStarted) < 2 ? quickFailures + 1 : 0
        if quickFailures == 3 { onDeviceFailed = true }
        if quickFailures == 5 { onNotWorking?() }
        if finished, !words.isEmpty { onFinal?(words) }
        // onFinal may have paused (the app is about to speak) or stopped listening.
        if listening, !paused { restart(after: isFinal ? .zero : .milliseconds(500)) }  // errors: no hot loop
    }

    /// After `silence` with no new words (less when the utterance has run too long), ends the audio so the recognizer sends the final result. If none comes,
    /// the words heard so far count, or a command would be lost and listening would never start again.
    private func endUtterance(after silence: Duration) {
        silenceTimer?.cancel()
        let ticket = generation
        silenceTimer = Task { [weak self] in
            try? await Task.sleep(for: silence)
            guard let self, !Task.isCancelled, ticket == self.generation else { return }
            self.utteranceEnded = true
            self.stopAudio()
            self.request?.endAudio()
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self.received(ticket, text: "", isFinal: true, failed: false)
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
        stopAudio()
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
    }
}
