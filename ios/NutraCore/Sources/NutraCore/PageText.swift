import Foundation

/// Turns text from a web page into one plain, short line. Nothing in it is ever run or shown as anything but text.
enum PageText {
    static func line(_ raw: String, max: Int) -> String {
        // Far more than is kept, so a huge text costs nothing.
        var text = String(String.UnicodeScalarView(raw.unicodeScalars.prefix(max * 20)))
        text = withoutTags(text)
        text = decoded(text)
        if text.contains("&") { text = decoded(text) }  // some sites encode twice
        var out = String.UnicodeScalarView()
        var space = false
        for scalar in text.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .format, .privateUse, .surrogate, .unassigned:
                continue  // zero-width characters and ones that turn the text around
            case .control, .lineSeparator, .paragraphSeparator, .spaceSeparator:
                space = !out.isEmpty
            default:
                if out.count >= max { return String(out) }
                if space { out.append(" ") }
                space = false
                out.append(scalar)
            }
        }
        return String(String(out).unicodeScalars.prefix(max)).trimmingCharacters(in: .whitespaces)
    }

    static func withoutTags(_ text: String) -> String {
        guard text.contains("<") else { return text }
        var out = ""
        var rest = text[...]
        while let open = rest.firstIndex(of: "<") {
            out += rest[..<open]
            let next = rest[rest.index(after: open)...]
            guard let first = next.first, first.isLetter || first == "/" || first == "!", let close = next.firstIndex(of: ">") else {
                out.append("<")
                rest = next
                continue
            }
            out.append(" ")
            rest = next[next.index(after: close)...]
        }
        return out + rest
    }

    static func decoded(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var out = ""
        var rest = text[...]
        while let amp = rest.firstIndex(of: "&") {
            out += rest[..<amp]
            let next = rest[rest.index(after: amp)...]
            if let end = next.prefix(12).firstIndex(of: ";"), let character = entity(String(next[..<end])) {
                out += character
                rest = next[next.index(after: end)...]
            } else {
                out.append("&")
                rest = next
            }
        }
        return out + rest
    }

    private static func entity(_ name: String) -> String? {
        if name.hasPrefix("#") {
            let digits = name.dropFirst()
            let isHex = digits.first == "x" || digits.first == "X"
            return UInt32(isHex ? digits.dropFirst() : digits, radix: isHex ? 16 : 10).flatMap(Unicode.Scalar.init).map { String($0) }
        }
        return entities[name]
    }

    /// The ones that turn up in ingredient lists.
    private static let entities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—", "frasl": "/",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "hellip": "…", "deg": "°", "times": "×", "bull": "•", "middot": "·",
        "frac12": "½", "half": "½", "frac14": "¼", "frac34": "¾", "frac13": "⅓", "frac23": "⅔", "frac15": "⅕", "frac18": "⅛",
        "frac38": "⅜", "frac58": "⅝", "frac78": "⅞", "ensp": " ", "emsp": " ", "thinsp": " ", "shy": "",
        "eacute": "é", "egrave": "è", "ecirc": "ê", "agrave": "à", "aacute": "á", "acirc": "â", "atilde": "ã", "auml": "ä",
        "aring": "å", "ccedil": "ç", "iacute": "í", "icirc": "î", "iuml": "ï", "ntilde": "ñ", "oacute": "ó", "ocirc": "ô",
        "ouml": "ö", "oslash": "ø", "uacute": "ú", "ucirc": "û", "uuml": "ü", "szlig": "ß", "aelig": "æ", "oelig": "œ",
    ]
}
