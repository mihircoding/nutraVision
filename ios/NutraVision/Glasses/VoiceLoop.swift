//
// Glasses Mode's hands-free loop: voice commands and on-screen buttons go through VoiceFlow, and VoiceLoop carries
// out the effects (capture and analyze, barcode lookup, log, speak). Recognition pauses while the app speaks, so it
// never hears itself. Holds one pending scan, which auto-discards after 60 s.
//

import AVFoundation
#if canImport(MWDATCore)
import MWDATCore
#endif
import NutraCore
import Observation
import UIKit

@Observable
@MainActor
final class VoiceLoop: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var state: VoiceState = .idle
    /// What the user is saying, or last said.
    private(set) var transcript = ""
    /// What the app last said. Errors are spoken, so this shows them too.
    private(set) var reply = ""
    /// A start-up problem (permissions, camera, glasses), shown until the next start.
    private(set) var error: String?
    /// The camera's start-up failure, when that's what `error` describes; the screen offers its fix.
    private(set) var cameraError: CameraSourceError?
    private(set) var isRunning = false
    /// False when voice commands can't work, so the screen doesn't claim to be listening. The buttons still work.
    private(set) var hearsVoice = true
    /// The microphone in use, e.g. "Ray-Ban Meta" or "iPhone"; nil until listening starts.
    private(set) var micName: String?
    @ObservationIgnored private var micIsGlasses = false
    /// The microphone, speech or camera permission is off: only Settings can fix that.
    private(set) var needsSettings = false
    /// The scan waiting for "add it" or "skip". ScanResultCard edits its grams through a binding.
    /// Removing the last item ends the scan; any other edit gives the user another 60 s.
    var pending: [AnalyzedItem] = [] {
        didSet {
            guard state == .awaitingConfirm else { return }
            if pending.isEmpty {
                state = .idle
                expiry?.cancel()
                verdict = nil
            } else {
                discardAfter60s()
            }
        }
    }
    /// The card's meal picker; on-screen Add uses it. Reset to the time-of-day meal for each scan.
    var selectedMeal: Meal = MealSlot.meal(at: Date())
    private(set) var pendingSource: FoodSource = .glassesAI
    /// The spoken verdict; the card computes its own as grams change.
    private(set) var verdict: Verdict?
    /// Called after an exit command, to close the screen.
    @ObservationIgnored var onExit: (() -> Void)?

    let source: any CameraSource
    private let app: AppModel
    private let speech: SpeechRecognizer
    private let synth = AVSpeechSynthesizer()
    /// The utterance playing now; a finish or cancel for any other one is ignored.
    @ObservationIgnored private var utterance: AVSpeechUtterance?
    @ObservationIgnored private var scanId = UUID()
    /// Whether the lookup or scan in progress came from a barcode.
    @ObservationIgnored private var handlingBarcode = false
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var expiry: Task<Void, Never>?

    private static let voiceNotWorking =
        "Voice commands aren't working. Check that Siri or Dictation is on in the iPhone's Settings. The buttons still work."
    private static let saveFailed = "Couldn't save. Say add it to try again."
    // ponytail: fixed wait after speaking so the end of our own sentence, still in the Bluetooth buffer, isn't
    // heard as "skip"; raise it if the glasses react to "...or skip".
    private static let echoTail: Duration = .milliseconds(500)

    init(source: any CameraSource, app: AppModel) {
        self.source = source
        self.app = app
        self.speech = SpeechRecognizer()
        super.init()
        synth.delegate = self
    }

    /// Starts listening, then the camera. Safe to call again after a stop.
    func start() async {
        guard !isRunning else { return }
        isRunning = true
        error = nil
        cameraError = nil
        hearsVoice = true
        needsSettings = false
        reply = ""
        micName = nil
        micIsGlasses = false
        source.onBarcode = { [weak self] code in self?.barcodeSeen(code) ?? true }
        #if canImport(MWDATCore)
        (source as? GlassesSession)?.onDisconnect = { [weak self] reason in self?.disconnected(reason) }
        #endif
        speech.onPartial = { [weak self] text in self?.hearing(text) }
        speech.onInterrupted = { [weak self] in self?.interrupted() }
        speech.onNotWorking = { [weak self] in
            guard let self else { return }
            self.hearsVoice = false
            self.error = Self.voiceNotWorking
            if self.usesGlasses { self.speak(Self.voiceNotWorking) }  // the phone may be in a pocket
        }
        speech.onMic = { [weak self] name, isGlasses in
            self?.micName = name
            self?.micIsGlasses = isGlasses
        }
        speech.onWorking = { [weak self] in self?.voiceWorks() }

        let allowed = await SpeechRecognizer.requestAuthorization()
        guard isRunning else { return }
        if allowed {
            do {
                try speech.start(glassesNames: glassesNames) { [weak self] texts in self?.heard(texts) }
                if usesGlasses { await speech.waitForGlassesMic() }
                guard isRunning else { return }
            } catch {
                self.error = error.localizedDescription
                hearsVoice = false
            }
        } else {
            hearsVoice = false
            needsSettings = true
            self.error = "Voice commands need Microphone and Speech Recognition access. Allow them for NutraVision in Settings."
        }

        do {
            try await source.start()
        } catch is CancellationError {
            // stop() ran while the camera was starting: the user left, nothing to report.
        } catch {
            guard isRunning else { return }
            self.error = error.localizedDescription
            cameraError = error as? CameraSourceError
            if cameraError == .phoneCameraDenied { needsSettings = true }
            let notConnected = (error as? CameraSourceError) == .glassesNotConnected
            halt(saying: notConnected ? SpokenText.glassesDisconnected : nil)
        }
        if usesGlasses { await sayReady() }
    }

    /// Once the picture is there, so "scan this" works as soon as it's offered.
    private func sayReady() async {
        while isRunning, !Task.isCancelled, source.latestFrame == nil { try? await Task.sleep(for: .milliseconds(200)) }
        guard isRunning, !Task.isCancelled, state == .idle, utterance == nil else { return }
        speak(hearsVoice ? SpokenText.ready(otherMic: micIsGlasses ? nil : micName) : SpokenText.voiceOff)
    }

    /// Stops everything at once: camera, listening and speech. Call when the screen closes.
    func stop() {
        utterance = nil
        synth.stopSpeaking(at: .immediate)
        halt(saying: nil)
    }

    /// Runs a voice command or button tap through VoiceFlow and carries out its effects.
    func handle(_ command: VoiceCommand) {
        let adds: Bool
        switch command {
        case .add, .addThenScan, .addThenExit: adds = true
        default: adds = false
        }
        if adds, state == .awaitingConfirm, pending.contains(where: { $0.grams <= 0 }) {
            speak(SpokenText.setAmount)  // a grams field on the card is empty or invalid
            return
        }
        let (next, effects) = VoiceFlow.next(state, command)
        state = next
        for effect in effects {
            switch effect {
            case .captureAndAnalyze:
                if usesGlasses { speak(SpokenText.scanning) }
                work = Task { await captureAndAnalyze() }
            case .log(let meal):
                // Snapshot now, and keep the task out of `work`: an exit or disconnect must not empty or
                // cancel a confirmed add.
                let items = pending, origin = pendingSource, id = scanId, shownVerdict = verdict
                discard()
                Task { await log(items, origin: origin, scanId: id, verdict: shownVerdict, meal: meal) }
            case .discard: discard()
            case .speak(let text): speak(text)
            case .speakStatus: speakStatus()
            case .repeatLast:
                if state == .awaitingConfirm { speakResult() } else { speak(reply.isEmpty ? SpokenText.helpIdle : reply) }
            case .stop:
                stop()
                onExit?()
            }
        }
    }

    // MARK: Events

    private func hearing(_ text: String) {
        transcript = text
        voiceWorks()
    }

    private func voiceWorks() {
        guard !hearsVoice else { return }
        hearsVoice = true
        if error == Self.voiceNotWorking { error = nil }
    }

    /// A call or Siri cut the app off mid-sentence. The synthesizer may never report that, and listening waits for it.
    private func interrupted() {
        guard let current = utterance else { return }
        synth.stopSpeaking(at: .immediate)
        doneSpeaking(ObjectIdentifier(current))
    }

    private func heard(_ texts: [String]) {
        transcript = texts.first ?? ""
        // "Yeah" in a conversation must not bring up "Nothing to add".
        if state == .idle, VoiceCommand.isBareYes(transcript) { return }
        handle(VoiceCommand.parse(alternatives: texts))
    }

    /// False when the code should be offered again: another product's barcode is being handled, and this one would
    /// otherwise count as seen for as long as it's in view. During a photo scan it is ignored for good: it's
    /// probably on the package just photographed, and would start a second scan of it.
    private func barcodeSeen(_ code: String) -> Bool {
        guard isRunning else { return true }
        guard state == .idle else { return !handlingBarcode }
        state = .analyzing  // looking up: a voice scan waits, exit still works
        handlingBarcode = true
        if usesGlasses { speak(SpokenText.barcodeFound) }
        work = Task { await lookUp(code) }
        return true
    }

    #if canImport(MWDATCore)
    /// `reason` is the SDK's explanation when it gave one: the glasses may still be connected (e.g. no Wi-Fi to them).
    private func disconnected(_ reason: String?) {
        guard isRunning else { return }
        if let reason { error = "The glasses camera stopped: \(reason)" }
        halt(saying: reason == nil ? SpokenText.glassesDisconnected : SpokenText.glassesCameraStopped)  // `reply` shows it
    }
    #endif

    /// Stops the camera and listening but lets `text` play out; the screen keeps showing the error.
    private func halt(saying text: String?) {
        isRunning = false
        work?.cancel()
        work = nil
        discard()
        state = .idle
        source.stop()
        if let text { speak(text) } else { speech.stop() }  // after speaking, doneSpeaking stops listening
    }

    // MARK: Effects

    /// False always without the Meta SDK.
    private var usesGlasses: Bool {
        #if canImport(MWDATCore)
        return source is GlassesSession
        #else
        return false
        #endif
    }

    /// The glasses' names in Meta AI, to find their microphone; nil when scanning with the phone camera.
    private var glassesNames: [String]? {
        guard usesGlasses else { return nil }
        #if canImport(MWDATCore)
        return Wearables.shared.devices.compactMap { Wearables.shared.deviceForIdentifier($0)?.nameOrId() }
        #else
        return nil
        #endif
    }

    /// How a photo scan is logged.
    private var photoSource: FoodSource { usesGlasses ? .glassesAI : .photoAI }

    private func captureAndAnalyze() async {
        handlingBarcode = false
        let image = await source.capturePhoto()
        guard !Task.isCancelled, state == .analyzing else { return }
        guard let image else {
            failed(SpokenText.cameraNotReady)  // still starting, or it never started: say so, not "couldn't analyze"
            return
        }
        guard let jpeg = ImagePrep.jpegForUpload(image) else {
            failed(SpokenText.analyzeFailed)
            return
        }
        do {
            let result = try await Backend.shared.analyzePhoto(jpeg: jpeg)
            guard !Task.isCancelled, state == .analyzing else { return }
            if result.isFood && !result.items.isEmpty {
                present(result.items, from: photoSource)
            } else {
                failed(SpokenText.notFood)
            }
        } catch {
            guard !Task.isCancelled, state == .analyzing else { return }
            failed(Self.spokenFailure(error))
        }
    }

    /// The server's own words when they're written for people (AI busy, daily limit, sign in); otherwise the short
    /// generic line. "AI analysis failed (…)" carries API codes for the logs, not for reading aloud.
    private static func spokenFailure(_ error: Error) -> String {
        if case BackendError.message(let text) = error, !text.hasPrefix("AI analysis failed") { return text }
        return SpokenText.analyzeFailed
    }

    private func lookUp(_ code: String) async {
        do {
            let product = try await Backend.shared.lookupBarcode(code).first
            guard !Task.isCancelled, state == .analyzing else { return }
            if let product {
                present([AnalyzedItem(product: product)], from: .barcode)
            } else {
                failed(SpokenText.productNotFound)
            }
        } catch {
            guard !Task.isCancelled, state == .analyzing else { return }
            failed(SpokenText.lookUpFailed)
        }
    }

    private func failed(_ text: String) {
        state = .idle
        speak(text)
    }

    private func present(_ items: [AnalyzedItem], from origin: FoodSource) {
        pending = items
        pendingSource = origin
        scanId = UUID()
        selectedMeal = MealSlot.meal(at: Date())
        state = .awaitingConfirm
        discardAfter60s()
        speakResult()
    }

    /// Worked out anew each time: the grams may have been edited since.
    private func speakResult() {
        let items = pending
        let total = items.map(\.nutrients).sum()
        let verdict = app.verdict(name: items.map(\.name).joined(separator: "\n"), item: total)
        self.verdict = verdict
        speak(SpokenText.scanResult(itemNames: items.map(\.name), total: total,
                                    lowConfidence: items.contains { $0.confidence == .low },
                                    verdict: verdict, conditionName: primaryConditionName,
                                    missing: app.missing(items.flatMap { $0.missing ?? [] }, in: items.map(\.nutrients))))
    }

    private func discard() {
        expiry?.cancel()
        expiry = nil
        pending = []
        verdict = nil
    }

    private func discardAfter60s() {
        expiry?.cancel()
        expiry = Task {
            try? await Task.sleep(for: .seconds(60))
            guard !Task.isCancelled, state == .awaitingConfirm else { return }
            state = .idle
            discard()
        }
    }

    /// One row per item with a shared scan id, in `meal` or the time-of-day meal; then the new day total.
    /// Runs to the end even after the screen closes: a confirmed add is saved, or its failure is reported.
    private func log(_ items: [AnalyzedItem], origin: FoodSource, scanId id: UUID, verdict shownVerdict: Verdict?,
                     meal: Meal?) async {
        let slot = meal ?? selectedMeal
        do {
            guard let userId = Backend.shared.userId else { throw BackendError.message("You're signed out.") }
            let rows = items.map {
                FoodLogRow(analyzed: $0, userId: userId, date: Date(), meal: slot, source: origin, scanId: id)
            }
            try await app.addLogs(rows)  // inserts, then reloads today
            guard isRunning else { return }  // closed meanwhile: saved, and nothing is spoken after exit
            if let today = app.today, today.loaded {
                speak(SpokenText.added(consumedKcal: today.consumed.kcal, goalKcal: app.dailyGoalKcal))
            } else {
                speak(SpokenText.addedOnly)  // the day's total isn't known
            }
        } catch {
            guard isRunning else {
                // Closed meanwhile, so nobody hears it: report it in the app-wide banner instead.
                app.banner = "Couldn't save your hands-free scan: \(error.localizedDescription)"
                return
            }
            if state == .idle && pending.isEmpty {  // nothing newer arrived: offer the same scan again
                pending = items
                pendingSource = origin
                scanId = id
                verdict = shownVerdict
                selectedMeal = slot
                state = .awaitingConfirm
                discardAfter60s()
                speak(Self.saveFailed)
            } else {  // "add it" would now mean the newer scan
                let text = SpokenText.lostSave(itemNames: items.map(\.name))
                app.banner = text
                speak(text)
            }
        }
    }

    /// Calories left, plus whichever of sodium, saturated fat and carbs is closest to its limit.
    private func speakStatus() {
        guard let today = app.today, today.loaded else {  // or it would offer the whole day's calories
            speak(SpokenText.dayNotLoaded)
            return
        }
        let eaten = today.consumed
        let targets = app.targets
        let limits: [(String, Double, Double)] = [("Sodium", eaten.sodiumMg, targets.sodiumMg),
                                                  ("Saturated fat", eaten.satFatG, targets.satFatG),
                                                  ("Carbs", eaten.carbsG, targets.carbsG)]
        var closest: (name: String, percent: Int)?
        var highest = 0.0
        for (name, used, limit) in limits where limit > 0 && used / limit > highest {
            highest = used / limit
            closest = (name: name, percent: Int((highest * 100).rounded()))
        }
        speak(SpokenText.status(consumedKcal: eaten.kcal, goalKcal: app.dailyGoalKcal, closestLimit: closest))
    }

    /// The primary condition's name, or nil for no condition.
    private var primaryConditionName: String? {
        guard let ids = app.profile?.conditions else { return nil }
        let condition = ConditionCatalog.condition(id: ConditionCatalog.primaryId(ids))
        return condition.id == "general" ? nil : condition.name
    }

    // MARK: Speaking

    private func speak(_ text: String) {
        reply = text
        speech.pause()  // so the app doesn't hear itself
        let next = AVSpeechUtterance(string: text)
        next.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance = next
        synth.stopSpeaking(at: .immediate)  // a newer sentence replaces the old one
        synth.speak(next)
        // Only the end of this sentence turns listening back on, and iOS may never report it, e.g. when a call or
        // another app took the audio first. Far longer than the sentence takes, so it never cuts one off.
        let id = ObjectIdentifier(next)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8 + Double(text.count) / 8))
            guard let self, let current = self.utterance, ObjectIdentifier(current) == id else { return }
            self.synth.stopSpeaking(at: .immediate)
            self.doneSpeaking(id)
        }
    }

    private func doneSpeaking(_ id: ObjectIdentifier) {
        guard let current = utterance, ObjectIdentifier(current) == id else { return }  // an interrupted one
        utterance = nil
        guard isRunning else {
            speech.stop()
            return
        }
        Task {
            try? await Task.sleep(for: Self.echoTail)
            guard isRunning, utterance == nil else { return }  // stopped, or speaking again
            speech.resume()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.doneSpeaking(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.doneSpeaking(id) }
    }
}
