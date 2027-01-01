import Foundation

public enum VoiceCommand: Equatable {
    case scan, add(Meal?), addThenScan(Meal?), addThenExit(Meal?), addAmount, whichMeal, skip, status, exit, none

    static func normalize(_ s: String) -> String {
        let mapped = s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").map { c -> Character in
            (c.isLetter || c.isNumber || c == "'") ? c : " "
        }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }

    /// Any of these means the food must not be saved.
    private static let refusals: Set<String> = [
        "skip", "no", "cancel", "nope", "nah", "nevermind", "wrong", "discard", "remove", "delete", "undo", "off", "nothing",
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
            case "skip", "cancel", "discard", "remove", "delete", "undo":
                return restarts || words[i - 1] == before && more  // "Skip. Scan this.", but "cancel scan" and "skip this scan" refuse
            case "add", "log":
                return more && ["this", "that", "it", "again"].contains(words[i + 1])  // "add that. Scan this."
            default:
                return true
            }
        }
    }

    public static func parse(_ text: String) -> VoiceCommand {
        let padded = (" " + normalize(text) + " ").replacingOccurrences(of: " stop spanning ", with: " stop scanning ")
        var words = padded.split(separator: " ").map(String.init)
        // "Scan this" is also heard as "scanned this".
        if words.count > 1, ["scanned", "scans"].contains(words[0]), ["this", "that", "it"].contains(words[1]) { words[0] = "scan" }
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
            default: return .exit
            }
        }
        if has(["how am i doing", "calories left", "remaining"]) { return .status }
        if let i = scanRequest(words) {
            // Two commands in one breath: "Add it. Scan this." must not lose the food.
            switch answer(Array(words[..<i])) {
            case .add(let meal): return .addThenScan(meal)
            case .addAmount: return .addAmount
            case .whichMeal: return .whichMeal
            default: return .scan
            }
        }
        if has(["what is this", "what's this", "what am i eating"]) { return .scan }
        return answer(words)
    }

    /// What was said about the food on screen.
    private static func answer(_ all: [String]) -> VoiceCommand {
        var words = all
        // "Add it and" before another command; "and" is also heard as "end".
        while words.count > 1, let last = words.last, ["and", "end", "then"].contains(last) { words.removeLast() }
        // "Add it" is also heard as "at it", and "add half" as "and half".
        if words == ["at", "it"] || words.starts(with: ["and", "half"]) { words[0] = "add" }
        // Said while agreeing.
        for phrase in [["why", "not"], ["no", "problem"], ["no", "worries"]] {
            while let i = words.indices.first(where: { words[$0...].starts(with: phrase) }) { words.removeSubrange(i..<(i + 2)) }
        }
        if words.starts(with: ["log", "out"]) { return .none }
        // "Add it" is also heard as "added" or "ad it". Only as the whole answer: "added to the list" is small talk.
        let isAnswer = words.dropFirst().allSatisfy { yesFillers.contains($0) || meals[$0] != nil }
        if isAnswer, let first = words.first {
            let next = words.dropFirst().first
            switch first {
            case "added", "ad", "save": if next == nil ? first != "save" : ["it", "that", "to", "for"].contains(next) { words[0] = "add" }
            case "edit": if next == nil || next == "to" || next == "for" { words[0] = "add" }
            default: break
            }
        }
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
        guard words.contains("add") || words.contains("log") || saysYes else { return .none }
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

public enum VoiceState: Equatable { case idle, analyzing, awaitingConfirm }

public enum VoiceEffect: Equatable {
    case captureAndAnalyze, log(Meal?), discard, speak(String), speakStatus, stop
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
