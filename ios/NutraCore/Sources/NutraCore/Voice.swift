import Foundation

public enum VoiceCommand: Equatable {
    case scan, add(Meal?), addThenScan(Meal?), addThenExit(Meal?), addAmount, whichMeal, skip, status, exit, none
    /// "How many calories is this?": scans, or repeats the result that is already waiting.
    case describe
    case help, repeatLast
    /// Sounded like "add it" (or "add it to dinner"), but not surely enough to save food: asks.
    case unclear, unclearMeal(Meal)
    /// Sounded like "add it", then clearly another command: asks when a scan is waiting, otherwise does the other one.
    indirect case unclearThen(VoiceCommand)

    /// The recognizer leans towards these.
    public static let phrases = [
        "scan this", "scan again", "take a picture", "what's this", "what's in this", "how many calories is this",
        "add it", "log it", "save it", "add it to breakfast", "add it to lunch", "add it to dinner", "add it to snacks",
        "don't add it", "skip", "skip it", "how am I doing", "calories left", "what can I say", "say that again",
        "stop scanning", "add it and stop scanning", "stop glasses",
    ]

    static func normalize(_ s: String) -> String {
        let mapped = s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").map { c -> Character in
            (c.isLetter || c.isNumber || c == "'") ? c : " "
        }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }

    /// Any of these means the food must not be saved.
    private static let refusals: Set<String> = [
        "skip", "skipped", "no", "cancel", "nope", "nah", "nevermind", "wrong", "discard", "remove", "delete", "undo", "off", "nothing",
    ]
    /// These refuse only next to a word about saving: "I won't add that", but not "I'm not sure" or "I can't hear you".
    private static let negations: Set<String> = [
        "not", "never", "don't", "dont", "won't", "wont", "can't", "cant", "cannot", "didn't", "didnt", "isn't", "isnt",
        "shouldn't", "shouldnt", "wouldn't", "wouldnt",
    ]
    private static let refusable: Set<String> = ["add", "log", "save", "keep", "want", "scan", "mind", "yes", "yeah", "yep", "yup"]
    private static let meals: [String: Meal] = ["breakfast": .breakfast, "lunch": .lunch, "dinner": .dinner,
                                                "snack": .snack, "snacks": .snack]
    /// All that may surround a bare "yes": "Yeah, I had a long day" isn't an answer.
    private static let yesFillers: Set<String> = [
        "yes", "yeah", "yep", "yup", "please", "thanks", "thank", "you", "to", "for", "my", "as", "a", "the", "it", "that", "that's",
        "do", "sure", "right", "correct", "ok", "okay", "good", "go", "ahead", "save", "sounds", "looks", "tonight", "today",
        "absolutely", "perfect", "great", "fine",
    ]
    /// Voice can't change a portion or leave an ingredient out.
    private static let amounts: Set<String> = [
        "half", "quarter", "third", "twice", "double", "triple", "couple", "servings", "portions",
        "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "hundred", "gram", "grams", "ounce", "ounces",
        "without", "except", "besides", "minus", "but", "only", "leave", "less", "more", "some", "most",
        "bit", "little", "part", "few", "bite", "bites",
    ]

    /// Where "scan" is a request, not the thing being refused or added: "cancel the scan", "add this scan".
    private static func scanRequest(_ words: [String]) -> Int? {
        words.indices.first { i in
            guard words[i] == "scan" else { return false }
            let more = i + 1 < words.count
            guard let before = words[..<i].last(where: {
                !["the", "this", "that", "a", "my", "want", "to", "last", "previous"].contains($0)
            }) else { return true }
            // "Not that. Scan this." and "Skip this. Scan this." are two sentences; "skip this scan" is one.
            let restarts = more && ["this", "that", "again"].contains(words[i + 1]) && ["this", "that", "it"].contains(words[i - 1])
            if negations.contains(before) { return restarts }
            switch before {
            case "skip", "skipped", "cancel", "discard", "remove", "delete", "undo":
                return restarts || words[i - 1] == before && more  // "Skip. Scan this.", but "cancel scan" and "skip this scan" refuse
            case "add", "log":
                return more && ["this", "that", "it", "again"].contains(words[i + 1])  // "add that. Scan this."
            default:
                return true
            }
        }
    }

    /// Words around a command that don't change it.
    private static func core(_ text: String) -> String {
        var words = normalize(text).split(separator: " ").map(String.init)
        if words.starts(with: ["can", "you"]) || words.starts(with: ["could", "you"]) { words.removeFirst(2) }
        while let first = words.first, ["hey", "ok", "okay", "please", "now", "um", "uh", "so"].contains(first) { words.removeFirst() }
        while let last = words.last, ["please", "now"].contains(last) { words.removeLast() }
        return words.joined(separator: " ")
    }

    /// What "scan this" turns into over a Bluetooth microphone. Only as the whole sentence: "can this wait?" isn't one.
    private static let soundsLikeScan: Set<String> = [
        "can this", "can these", "scanned this", "scanned it", "scans this", "skin this", "scam this", "skim this", "stan this",
    ]
    /// Could be "add it" or "log it", but also the end of "look at it" or "I had it": ask, never save.
    private static let soundsLikeAdd: Set<String> = [
        "at it", "ad it", "added", "added it", "had it", "edit", "edit it", "adding it", "lock it", "logged it", "log in",
    ]
    /// "Added to dinner" is how "add it to dinner" is often heard.
    private static func soundsLikeAddWithMeal(_ text: String) -> Meal? {
        let words = text.split(separator: " ").map(String.init)
        guard let last = words.last, let meal = meals[last],
              let to = words.lastIndex(where: { ["to", "for"].contains($0) }),
              words[(to + 1)..<(words.count - 1)].allSatisfy({ ["my", "the"].contains($0) }) else { return nil }
        return ["added", "edit", "at it", "ad it", "added it", "edit it"].contains(words[..<to].joined(separator: " ")) ? meal : nil
    }
    private static let pictures: Set<String> = Set(["a picture", "a photo", "another picture", "another photo"].flatMap { what in
        ["", " of this", " of it", " of my food", " of the food", " of this food"].map { "take \(what)\($0)" }
    })
    /// Nothing that saves food: "add it" may go on with "to lunch" or "no, wait".
    private static let complete: Set<String> = [
        "scan", "scan this", "scan it", "scan that", "scan again", "skip", "skip it", "skip this", "skip that",
        "stop scanning", "stop glasses", "how am i doing", "say that again", "what can i say",
    ]

    /// True when a sentence still being recognized can be acted on after a shorter silence.
    public static func isComplete(_ partial: String) -> Bool { complete.contains(core(partial)) }

    /// "Yes" or "yeah, sounds good": an answer only when a scan is waiting.
    public static func isBareYes(_ text: String) -> Bool {
        guard case .add = parse(text) else { return false }
        return !normalize(text).split(separator: " ").contains { ["add", "log", "save", "edit"].contains($0) }
    }

    /// "Hey Meta, take a picture" is for the glasses' own assistant.
    private static func isForMeta(_ text: String) -> Bool { (" " + normalize(text) + " ").contains(" hey meta ") }

    /// Picks a command from the recognizer's guesses, best first. Food is saved only on the best guess, and only when
    /// no other guess says something else about saving.
    public static func parse(alternatives texts: [String]) -> VoiceCommand {
        guard let best = texts.first, !texts.contains(where: isForMeta) else { return .none }
        let command = parse(best)
        let others = texts.dropFirst().filter { normalize($0) != normalize(best) }
        switch command {
        case .add(let meal), .addThenScan(let meal), .addThenExit(let meal):
            var otherMeal = false
            for other in others {
                switch parse(other) {
                case .add(let m), .addThenScan(let m), .addThenExit(let m): if let m, m != meal { otherMeal = true }
                case .skip, .addAmount, .whichMeal, .exit: return .unclear
                default:  // "did you add it", "I'm not at it"
                    let words = normalize(other).split(separator: " ").map(String.init)
                    if words.contains(where: { $0 == "add" || $0 == "log" || negations.contains($0) }) { return .unclear }
                }
            }
            return otherMeal ? .whichMeal : command
        case .scan, .exit:
            // Another guess also saves the food: doing only this would lose it.
            let saves = others.contains {
                switch parse($0) {
                case .addThenScan, .addThenExit, .unclearThen: return true
                default: return false
                }
            }
            return saves ? .unclearThen(command) : command
        case .none:
            // Short guesses only: a command found inside a long sentence is probably background talk.
            let guesses = others.filter { normalize($0).split(separator: " ").count <= 4 }.map(parse).filter { $0 != .none }
            guard let first = guesses.first else { return .none }
            let saves = guesses.contains {
                switch $0 {
                case .add, .addThenScan, .addThenExit, .unclear, .unclearMeal, .unclearThen: return true
                default: return false
                }
            }
            switch first {
            case .scan, .describe, .skip, .status, .help, .repeatLast: return saves ? .unclear : first
            default: return .unclear
            }
        default:
            return command
        }
    }

    public static func parse(_ text: String) -> VoiceCommand {
        if isForMeta(text) { return .none }
        let whole = core(text)
        if soundsLikeScan.contains(whole) || pictures.contains(whole) { return .scan }
        if ["help", "help me", "what can i say", "what do i say", "what can you do"].contains(whole) { return .help }
        if ["repeat", "repeat it", "repeat that", "say that again", "say it again", "what did you say"].contains(whole) { return .repeatLast }
        let command = parseSentence(text)
        // Said to the app by name, so silence would leave the user guessing.
        let named = ["nutravision", "nutra vision", "nutrivision", "nutri vision"].contains { normalize(text).contains($0) }
        return command == .none && named ? .help : command
    }

    private static func parseSentence(_ text: String) -> VoiceCommand {
        let padded = (" " + normalize(text) + " ").replacingOccurrences(of: " stop spanning ", with: " stop scanning ")
        let words = padded.split(separator: " ").map(String.init)
        func has(_ phrases: [String]) -> Bool { phrases.contains { padded.contains(" " + $0 + " ") } }
        // "stop scan" only at the end: "Stop. Scan this." asks for a scan.
        if has(["stop glasses", "stop scanning", "stop the scan", "stop hands free", "exit"])
            || padded.hasSuffix(" stop scan ") || padded.hasSuffix(" stop scan please ")
            || [["stop"], ["quit"], ["close"]].contains(words) {
            // "Add it and stop scanning" must not lose the food.
            let end = words.firstIndex { ["stop", "exit", "quit", "close"].contains($0) } ?? 0
            switch answer(Array(words[..<end])) {
            case .add(let meal): return .addThenExit(meal)
            case .addAmount: return .addAmount
            case .whichMeal: return .whichMeal
            case .unclear, .unclearMeal: return .unclearThen(.exit)
            default: return .exit
            }
        }
        if has(["how am i doing", "calories left", "remaining"]) { return .status }
        if has(["how many calories"]), has(["left", "today", "have i", "did i", "do i have"]) { return .status }
        if let i = scanRequest(words) {
            // Two commands in one breath: "Add it. Scan this." must not lose the food.
            switch answer(Array(words[..<i])) {
            case .add(let meal): return .addThenScan(meal)
            case .addAmount: return .addAmount
            case .whichMeal: return .whichMeal
            case .unclear, .unclearMeal: return .unclearThen(.scan)
            default: return .scan
            }
        }
        if has(["what is this", "what's this", "what am i eating"]) { return .scan }
        if has(["what is in this", "what's in this", "whats in this"]) || padded.hasSuffix(" how many calories ")
            || has(["how many calories"]) && has(["this", "in it"]) { return .describe }
        return answer(words)
    }

    /// What was said about the food on screen.
    private static func answer(_ all: [String]) -> VoiceCommand {
        var words = all
        // "Add it and" before another command; "and" is also heard as "end".
        while words.count > 1, let last = words.last, ["and", "end", "then"].contains(last) { words.removeLast() }
        if words.starts(with: ["and", "half"]) { words[0] = "add" }  // how "add half" can be heard
        // Said while agreeing.
        for phrase in [["why", "not"], ["no", "problem"], ["no", "worries"]] {
            while let i = words.indices.first(where: { words[$0...].starts(with: phrase) }) { words.removeSubrange(i..<(i + 2)) }
        }
        if words.starts(with: ["log", "out"]) { return .none }
        // "Add it two lunch" and "add it to launch" are how "add it to lunch" can be heard.
        for i in words.indices.dropFirst().dropLast() where ["it", "that", "this"].contains(words[i - 1]) {
            guard ["to", "two", "2", "too", "for", "four", "4"].contains(words[i]) else { continue }
            let next = ["launch": "lunch", "diner": "dinner"][words[i + 1]] ?? words[i + 1]
            if ["breakfast", "lunch", "dinner"].contains(next) {
                words[i] = "to"
                words[i + 1] = next
            }
        }
        let heard = core(words.joined(separator: " "))
        if soundsLikeAdd.contains(heard) { return .unclear }
        if let meal = soundsLikeAddWithMeal(heard) { return .unclearMeal(meal) }
        // "Did you add it?" and "Should I add it?" don't ask to.
        if let first = words.first, ["did", "should", "have", "has", "was"].contains(first) || words.starts(with: ["can", "i"]) {
            return .none
        }
        // "Dinner, not lunch" is a correction, not a refusal: drop the meal that isn't meant.
        var ruledOutMeal = false
        while let i = words.indices.first(where: { i in
            guard ["not", "instead", "rather"].contains(words[i]) else { return false }
            let next = words[(i + 1)...].first { !["to", "for", "my", "as", "a", "of", "than"].contains($0) }
            return next.map { meals[$0] != nil } ?? false
        }), let meal = words[i...].firstIndex(where: { meals[$0] != nil }) {
            words.removeSubrange(i...meal)
            ruledOutMeal = true
        }
        // Before "add": "don't add it" must never save the food.
        if words.contains(where: refusals.contains) { return .skip }
        if words.contains(where: negations.contains) {
            return words.count == 1 && words != ["not"] || words.contains(where: refusable.contains) ? .skip : .none
        }

        let saysYes = words.contains { ["yes", "yeah", "yep", "yup"].contains($0) }
            && words.allSatisfy { yesFillers.contains($0) || meals[$0] != nil }
        // Not "save it for later".
        let saves = words.first == "save" && words.count > 1 && ["it", "that"].contains(words[1])
            && words.allSatisfy { yesFillers.contains($0) || meals[$0] != nil }
        guard words.contains("add") || words.contains("log") || saysYes || saves else { return .none }
        // Logging a full portion for "add half" would be wrong. "All three" is everything on the plate.
        let changesAmount = words.indices.contains { i in
            guard amounts.contains(words[i]) || (words[i] != "1" && words[i].allSatisfy(\.isNumber)) else { return false }
            return !(i > 0 && words[i - 1] == "all" && words[i] != "but") && !words[i...].starts(with: ["quarter", "pounder"])
        }
        // "Add just the rice", but not "just add it".
        let justSome = zip(words, words.dropFirst()).contains { $0 == "just" && $1 == "the" }
        if changesAmount || justSome { return .addAmount }
        let meal = words.last { meals[$0] != nil }.flatMap { meals[$0] }
        // "Add it, not for lunch": the time of day would pick lunch.
        return meal == nil && ruledOutMeal ? .whichMeal : .add(meal)
    }
}

/// Which Bluetooth microphone belongs to the glasses, when AirPods or a car may be connected too.
public enum GlassesMic {
    /// `deviceNames` are the glasses' names in Meta AI, for glasses the user renamed.
    public static func matches(_ port: String, deviceNames: [String] = []) -> Bool {
        let name = " " + VoiceCommand.normalize(port) + " "
        return (["meta", "ray ban", "rayban", "oakley"] + deviceNames.map(VoiceCommand.normalize))
            .contains { !$0.isEmpty && name.contains(" \($0) ") }
    }
}

public enum VoiceState: Equatable { case idle, analyzing, awaitingConfirm }

public enum VoiceEffect: Equatable {
    case captureAndAnalyze, log(Meal?), discard, speak(String), speakStatus, repeatLast, stop
}

public enum VoiceFlow {
    public static func next(_ state: VoiceState, _ command: VoiceCommand) -> (VoiceState, [VoiceEffect]) {
        switch (state, command) {
        case (.idle, .scan): return (.analyzing, [.captureAndAnalyze])
        case (.awaitingConfirm, .scan): return (.analyzing, [.discard, .captureAndAnalyze])
        case (.awaitingConfirm, .add(let m)): return (.idle, [.log(m)])
        case (.awaitingConfirm, .addAmount): return (state, [.speak(SpokenText.setAmount)])
        case (.idle, .addThenScan): return (.analyzing, [.captureAndAnalyze])
        case (.awaitingConfirm, .addThenScan(let m)): return (.analyzing, [.log(m), .captureAndAnalyze])
        case (.awaitingConfirm, .addThenExit(let m)): return (.idle, [.log(m), .stop])
        case (_, .addThenExit): return (.idle, [.stop])
        case (.awaitingConfirm, .whichMeal): return (state, [.speak(SpokenText.whichMeal)])
        case (.idle, .add), (.idle, .addAmount), (.idle, .whichMeal): return (.idle, [.speak(SpokenText.nothingPending)])
        case (.awaitingConfirm, .skip): return (.idle, [.discard, .speak(SpokenText.skipped)])
        case (.idle, .status), (.awaitingConfirm, .status): return (state, [.speakStatus])
        case (.idle, .describe): return (.analyzing, [.captureAndAnalyze])
        case (.awaitingConfirm, .describe), (.awaitingConfirm, .repeatLast), (.idle, .repeatLast): return (state, [.repeatLast])
        case (.idle, .help): return (state, [.speak(SpokenText.helpIdle)])
        case (.awaitingConfirm, .help): return (state, [.speak(SpokenText.helpPending)])
        // Only with a scan waiting: otherwise it's most likely talk that isn't meant for the app.
        case (.awaitingConfirm, .unclear), (.awaitingConfirm, .unclearThen): return (state, [.speak(SpokenText.unclear)])
        case (.awaitingConfirm, .unclearMeal(let m)): return (state, [.speak(SpokenText.unclear(m))])
        case (_, .unclearThen(let other)): return next(state, other)
        case (.awaitingConfirm, .exit): return (.idle, [.discard, .stop])
        case (_, .exit): return (.idle, [.stop])
        default: return (state, [])
        }
    }
}

public enum SpokenText {
    public static let notFood = "I don't see food. Try again."
    public static let analyzeFailed = "Couldn't analyze. Try again."
    public static let productNotFound = "I couldn't find that product. Try saying scan this."
    public static let nothingPending = "Nothing to add. Say scan this first."
    public static let skipped = "Skipped."
    public static let setAmount = "Set the amount on your phone, then say add it."
    public static let whichMeal = "Which meal? Say add it to breakfast, lunch, dinner or snack."
    public static let lookUpFailed = "Couldn't look up that barcode. Move it away, then show it again."
    public static let dayNotLoaded = "Today's food hasn't loaded yet, so I can't tell. Try again in a moment."
    public static let addedOnly = "Added."
    public static let scanning = "Scanning."
    public static let barcodeFound = "Found a barcode."
    public static let voiceOff = "Voice commands are off. Check your phone."
    public static let unclear = "I'm not sure I heard you. Say yes to add it, or skip."
    /// Names the meal, as a bare "yes" picks it by the time of day.
    public static func unclear(_ meal: Meal) -> String {
        "I'm not sure I heard you. Say yes to \(meal.rawValue) to add it, or skip."
    }
    public static let helpPending = "You can say add it, add it to lunch, say that again, or skip."
    // Ends in words that aren't a command, in case the microphone catches the end of it.
    public static let helpIdle =
        "Say scan this to scan your food, or how am I doing to hear your day. To leave, say stop scanning when you're done."

    /// Said once the glasses' picture is there. `otherMic` is the microphone in use when it isn't the glasses'.
    public static func ready(otherMic: String?) -> String {
        let mic = otherMic.map { "The glasses' microphone isn't connected, so I'm listening through \($0) instead. " } ?? ""
        return "Ready. \(mic)Say scan this when you're looking at your food."
    }

    /// A save that failed after another scan took its place, so "add it" can't retry it.
    public static func lostSave(itemNames: [String]) -> String {
        "Couldn't save \(itemNames.count == 1 ? itemNames[0] : "the last \(itemNames.count) items"). Scan it again."
    }
    public static let glassesDisconnected = "Glasses disconnected."
    public static let glassesCameraStopped = "The glasses camera stopped. Check your phone."
    public static let cameraNotReady = "The camera isn't on yet. Wait for the picture, then try again."

    private static func n(_ x: Double) -> Int { Int(x.rounded()) }

    public static func scanResult(itemNames: [String], total: Nutrients, lowConfidence: Bool,
                                  verdict: Verdict, conditionName: String?, missing: [String] = []) -> String {
        let label = itemNames.count == 1 ? itemNames[0] : "\(itemNames.count) items"
        let what = lowConfidence ? "I think this is " + label : label
        var s = "\(what), about \(n(total.kcal)) calories and \(n(total.proteinG)) grams of protein. \(verdict.level.rawValue)"
        if var name = conditionName {
            if name.hasSuffix(")"), let open = name.range(of: " (", options: .backwards) {
                name = String(name[..<open.lowerBound])
            }
            s += " for your \(name) plan"
        }
        if let r = verdict.reasons.first?.text, let f = r.first {
            s += ": " + String(f).lowercased() + String(r.dropFirst())
        }
        if let note = MissingNutrients.note(missing) { s += ". " + note.dropLast() }
        return s + ". Say add it or skip."
    }

    public static func added(consumedKcal: Double, goalKcal: Double) -> String {
        "Added. \(n(consumedKcal)) of \(n(goalKcal)) calories today."
    }

    public static func status(consumedKcal: Double, goalKcal: Double, closestLimit: (name: String, percent: Int)?) -> String {
        let left = n(goalKcal) - n(consumedKcal)
        var s = left >= 0 ? "You have \(left) calories left today." : "You're \(-left) calories over today's goal."
        if let c = closestLimit { s += " \(c.name) is at \(c.percent)% of your limit." }
        return s
    }
}
