import Foundation

public enum VoiceCommand: Equatable {
    case scan, add(Meal?), addAmount, skip, status, exit, none

    static func normalize(_ s: String) -> String {
        let mapped = s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").map { c -> Character in
            (c.isLetter || c.isNumber || c == "'") ? c : " "
        }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }

    /// Any of these means the food must not be saved: "I won't add that", "never add it".
    private static let refusals: Set<String> = [
        "skip", "no", "cancel", "nope", "nah", "not", "never", "nevermind", "wrong", "discard", "don't", "dont", "won't", "wont",
        "can't", "cant", "cannot", "didn't", "didnt", "isn't", "isnt", "shouldn't", "shouldnt", "wouldn't", "wouldnt",
    ]
    private static let meals: [String: Meal] = ["breakfast": .breakfast, "lunch": .lunch, "dinner": .dinner,
                                                "snack": .snack, "snacks": .snack]
    /// All that may surround a bare "yes": "Yeah, I had a long day" isn't an answer.
    private static let yesFillers: Set<String> = [
        "yes", "yeah", "yep", "please", "thanks", "thank", "you", "to", "for", "my", "as", "a", "the", "it", "that", "that's",
        "do", "sure", "right", "correct", "ok", "okay", "good",
    ]
    private static let amounts: Set<String> = [
        "half", "quarter", "third", "twice", "double", "triple", "couple", "servings", "portions",
        "two", "three", "four", "five", "six",
    ]

    /// "Scan" as a request, not as the thing being refused or added: "cancel the scan", "add this scan".
    private static func asksToScan(_ words: [String]) -> Bool {
        words.indices.contains { i in
            guard words[i] == "scan" else { return false }
            let before = words[..<i].last { !["the", "this", "that", "a", "my", "want", "to"].contains($0) }
            // "No, scan this" and "Wrong. Scan it again" ask for a new scan.
            guard let before, before != "no", before != "nope", before != "wrong" else { return true }
            return !refusals.contains(before) && before != "add" && before != "log"
        }
    }

    public static func parse(_ text: String) -> VoiceCommand {
        let padded = " " + normalize(text) + " "
        var words = padded.split(separator: " ").map(String.init)
        func has(_ phrases: [String]) -> Bool { phrases.contains { padded.contains(" " + $0 + " ") } }
        // "stop scan" only at the end: "Stop. Scan this." asks for a scan.
        if has(["stop glasses", "stop scanning", "stop hands free", "exit"]) || padded.hasSuffix(" stop scan ") { return .exit }
        if has(["how am i doing", "calories left", "remaining"]) { return .status }
        if asksToScan(words) || has(["what is this", "what's this", "what am i eating"]) { return .scan }

        // "Dinner, not lunch" is a correction, not a refusal: drop the meal that isn't meant.
        while let i = words.indices.first(where: { i in
            guard words[i] == "not" else { return false }
            let next = words[(i + 1)...].first { !["to", "for", "my", "as", "a"].contains($0) }
            return next.map { meals[$0] != nil } ?? false
        }), let meal = words[i...].firstIndex(where: { meals[$0] != nil }) {
            words.removeSubrange(i...meal)
        }
        // Before "add": "don't add it" must never save the food.
        if words.contains(where: refusals.contains) { return .skip }

        let saysYes = words.contains { ["yes", "yeah", "yep"].contains($0) }
            && words.allSatisfy { yesFillers.contains($0) || meals[$0] != nil }
        // "Add it" is often heard as "edit".
        guard words.contains("add") || words.contains("log") || saysYes || words == ["edit"] else { return .none }
        // Voice can't set a portion, and logging a full one for "add half" would be wrong.
        if words.contains(where: { amounts.contains($0) || ($0 != "1" && $0.allSatisfy(\.isNumber)) }) { return .addAmount }
        return .add(words.last { meals[$0] != nil }.flatMap { meals[$0] })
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
        case (.idle, .add), (.idle, .addAmount): return (.idle, [.speak(SpokenText.nothingPending)])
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
