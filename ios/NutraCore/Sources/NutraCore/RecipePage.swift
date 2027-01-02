import Foundation

/// What the app takes from a recipe page or a pasted text: the name, the servings and the ingredients. Not the steps or
/// the photos; those stay on the site.
public struct ImportedRecipe: Equatable, Sendable {
    public static let maxLines = 100
    public static let maxLineLength = 200

    public var name: String?
    public var servings: Int?
    /// One per ingredient, as written.
    public var lines: [String]
    /// How many ingredients didn't fit.
    public var leftOut = 0

    init(name: String?, servings: Int?, lines all: [String]) {
        self.name = name.map { PageText.line($0, max: 120) }.flatMap { $0.isEmpty ? nil : $0 }
        self.servings = servings
        let clean = all.prefix(1000).map { PageText.line($0, max: Self.maxLineLength) }.filter { !$0.isEmpty && !IngredientLine.isHeading($0) }
        lines = Array(clean.prefix(Self.maxLines))
        leftOut = clean.count - lines.count
    }
}

/// Reads the schema.org recipe in a web page: the block many sites add for search engines (JSON-LD), or else marks in
/// the page itself (microdata). Nothing in the page is run, followed or loaded.
public enum RecipePage {
    /// Larger pages are refused.
    public static let maxBytes = 5_000_000

    public static func recipe(in page: Data, charset: String? = nil) -> ImportedRecipe? {
        guard page.count <= maxBytes else { return nil }
        // Everything looked for is plain ASCII, so bytes are enough and much faster than characters.
        var scanner = TagScanner(Array(page))
        let isLatin = ["iso-8859-1", "windows-1252", "latin1", "us-ascii"].contains(charset?.lowercased() ?? "")
        func text(_ bytes: ArraySlice<UInt8>) -> String {
            if !isLatin || String(validatingUTF8: bytes.map { CChar(bitPattern: $0) } + [0]) != nil { return String(decoding: bytes, as: UTF8.self) }
            return String(data: Data(bytes), encoding: .windowsCP1252) ?? String(decoding: bytes, as: UTF8.self)
        }
        var microdata = Microdata()
        var blocks = 0
        while let tag = scanner.next() {
            if tag.name == "script" {
                guard !tag.isClosing else { continue }
                let body = scanner.skip(to: "script")
                guard tag["type"]?.lowercased().contains("ld+json") == true, blocks < 50 else { continue }
                blocks += 1
                if let recipe = json(text(body)) { return recipe }
            } else if tag.name == "style", !tag.isClosing {
                _ = scanner.skip(to: tag.name)
            } else {
                microdata.read(tag, in: &scanner, text: text)
            }
        }
        return microdata.recipe
    }

    // MARK: JSON-LD

    static func json(_ text: String) -> ImportedRecipe? {
        // Some sites wrap it in a comment.
        let text = text.replacingOccurrences(of: "<![CDATA[", with: "").replacingOccurrences(of: "]]>", with: "")
        guard let start = text.firstIndex(where: { $0 == "{" || $0 == "[" }),
              let end = text.lastIndex(where: { $0 == "}" || $0 == "]" }), start < end else { return nil }
        let body = String(text[start...end])
        // Line breaks inside a text are not allowed in JSON, but common.
        let root = parse(body) ?? parse(String(String.UnicodeScalarView(body.unicodeScalars.map { $0.value < 32 ? " " : $0 })))
        var budget = 2000
        return root.flatMap { find($0, depth: 0, budget: &budget) }
    }

    private static func parse(_ text: String) -> Any? { try? JSONSerialization.jsonObject(with: Data(text.utf8)) }

    /// The first recipe with ingredients, where sites put them.
    private static func find(_ value: Any, depth: Int, budget: inout Int) -> ImportedRecipe? {
        budget -= 1
        guard depth < 8, budget > 0 else { return nil }
        if let list = value as? [Any] {
            for item in list { if let found = find(item, depth: depth + 1, budget: &budget) { return found } }
            return nil
        }
        guard let object = value as? [String: Any] else { return nil }
        if isRecipe(object["@type"]), let recipe = recipe(object) { return recipe }
        for key in ["@graph", "mainEntity", "mainEntityOfPage", "hasPart", "itemListElement", "item"] {
            if let inner = object[key], let found = find(inner, depth: depth + 1, budget: &budget) { return found }
        }
        return nil
    }

    private static func isRecipe(_ type: Any?) -> Bool {
        strings(type).contains { ["recipe", "schema:recipe", "http://schema.org/recipe", "https://schema.org/recipe"].contains($0.lowercased()) }
    }

    private static func recipe(_ object: [String: Any]) -> ImportedRecipe? {
        var lines = strings(object["recipeIngredient"] ?? object["ingredients"])
        if lines.count == 1 { lines = lines[0].split(whereSeparator: \.isNewline).map(String.init) }
        let recipe = ImportedRecipe(name: strings(object["name"] ?? object["headline"]).first,
                                    servings: servings(strings(object["recipeYield"] ?? object["yield"])), lines: lines)
        return recipe.lines.isEmpty ? nil : recipe
    }

    private static func strings(_ value: Any?) -> [String] {
        switch value {
        case let text as String: return [text]
        case let number as NSNumber: return [number.stringValue]
        case let list as [Any]: return list.prefix(1000).flatMap { $0 is [Any] ? [] : strings($0) }
        case let object as [String: Any]: return (object["name"] as? String ?? object["@value"] as? String).map { [$0] } ?? []
        default: return []
        }
    }

    // MARK: Servings

    /// "Serves 4 to 6" is 4, "2 dozen cookies" is 24, "1 loaf (12 slices)" is 12.
    static func servings(_ texts: [String]) -> Int? {
        var fallback: Int?
        for text in texts.prefix(10) {
            let words = PageText.line(text, max: 200).lowercased().replacingOccurrences(of: "(", with: " bracket ").split { !$0.isLetter && !$0.isNumber && $0 != "." && $0 != "/" }.map(String.init)
            for (i, word) in words.enumerated() {
                guard let value = Double(word), value >= 1, value <= 100 else { continue }
                let after = words[(i + 1)...].prefix { $0 == "to" || Double($0) != nil || $0 == "generous" || $0 == "large" }
                let next = i + 1 + after.count < words.count ? words[i + 1 + after.count] : ""
                let before = i > 0 ? words[i - 1] : ""
                let count = next == "dozen" ? value * 12 : value
                guard count <= 100 else { continue }
                if ["serving", "servings", "people", "persons", "person", "portions", "portion", "slices", "serves"].contains(next)
                    || ["serves", "servings", "serving", "feeds"].contains(before) || before == "for" && next == "" {
                    return Int(count.rounded())
                }
                // "9-inch", "500 g": a size, not how many.
                if !["inch", "in", "cm", "g", "kg", "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds", "ml", "l", "cup", "cups",
                     "liters", "litres", "quart", "quarts", "min", "minutes"].contains(next), fallback == nil {
                    fallback = Int(count.rounded())
                }
            }
        }
        return fallback
    }

    // MARK: Microdata

    private struct Microdata {
        private var inRecipe = false
        private var done = false
        private var nested = false
        private var name: String?
        private var yields: [String] = []
        private var lines: [String] = []

        var recipe: ImportedRecipe? {
            let recipe = ImportedRecipe(name: name, servings: RecipePage.servings(yields), lines: lines)
            return recipe.lines.isEmpty ? nil : recipe
        }

        mutating func read(_ tag: TagScanner.Tag, in scanner: inout TagScanner, text: (ArraySlice<UInt8>) -> String) {
            guard !tag.isClosing, !done else { return }
            if let type = tag["itemtype"]?.lowercased() {
                if type.contains("schema.org/recipe") {
                    done = inRecipe && !lines.isEmpty  // a second recipe on the page
                    inRecipe = true
                    nested = false
                    return
                }
                nested = true  // an author or a rating has a name too
            }
            guard inRecipe, let property = tag["itemprop"]?.lowercased() else { return }
            switch property {
            case "recipeingredient", "ingredients":
                if lines.count < 1000 { lines.append(tag["content"] ?? text(scanner.content(of: tag.name))) }
            case "recipeyield", "yield":
                if yields.count < 10 { yields.append(tag["content"] ?? text(scanner.content(of: tag.name))) }
            case "name":
                let isHeading = ["h1", "h2", "h3"].contains(tag.name)
                if name == nil, isHeading || !nested { name = tag["content"] ?? text(scanner.content(of: tag.name)) }
            default:
                break
            }
        }
    }
}

/// Goes through a page from tag to tag, once. Built for untrusted input: it never goes back further than one element.
struct TagScanner {
    struct Tag {
        let name: String
        let isClosing: Bool
        fileprivate let attributes: [(String, String)]

        subscript(_ name: String) -> String? { attributes.first { $0.0 == name }?.1 }
    }

    private let bytes: [UInt8]
    private var at = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    private static func lower(_ byte: UInt8) -> UInt8 { byte >= 65 && byte <= 90 ? byte + 32 : byte }
    private static func isLetter(_ byte: UInt8) -> Bool { lower(byte) >= 97 && lower(byte) <= 122 }
    private static func isSpace(_ byte: UInt8) -> Bool { byte <= 32 }

    private func has(_ word: String, at index: Int) -> Bool {
        let word = word.utf8
        guard index + word.count <= bytes.count else { return false }
        return zip(bytes[index...], word).allSatisfy { Self.lower($0) == $1 }
    }

    mutating func next() -> Tag? {
        while at < bytes.count {
            guard bytes[at] == 60 /* < */ else { at += 1; continue }
            if has("<!--", at: at) {
                at += 4
                while at < bytes.count, !has("-->", at: at) { at += 1 }
                continue
            }
            let isClosing = at + 1 < bytes.count && bytes[at + 1] == 47  // "/"
            let start = at + (isClosing ? 2 : 1)
            guard start < bytes.count, Self.isLetter(bytes[start]) else { at += 1; continue }
            return tag(from: start, isClosing: isClosing)
        }
        return nil
    }

    private mutating func tag(from start: Int, isClosing: Bool) -> Tag {
        func word(_ range: Range<Int>) -> String { String(decoding: bytes[range].map(Self.lower), as: UTF8.self) }
        var i = start
        while i < bytes.count, !Self.isSpace(bytes[i]), bytes[i] != 62, bytes[i] != 47 { i += 1 }
        let name = word(start..<min(i, start + 30))
        var attributes: [(String, String)] = []
        while i < bytes.count, bytes[i] != 62 /* > */ {
            guard !Self.isSpace(bytes[i]), bytes[i] != 47 else { i += 1; continue }
            let from = i
            i += 1
            while i < bytes.count, !Self.isSpace(bytes[i]), bytes[i] != 61, bytes[i] != 62, bytes[i] != 47 { i += 1 }
            let key = from..<i
            var j = i
            while j < bytes.count, Self.isSpace(bytes[j]) { j += 1 }
            var value = i..<i
            if j < bytes.count, bytes[j] == 61 /* = */ {
                i = j + 1
                while i < bytes.count, Self.isSpace(bytes[i]) { i += 1 }
                if i < bytes.count, bytes[i] == 34 || bytes[i] == 39 {
                    let quote = bytes[i]
                    let from = i + 1
                    i = from
                    while i < bytes.count, bytes[i] != quote { i += 1 }
                    value = from..<i
                    i = min(i + 1, bytes.count)
                } else {
                    let from = i
                    while i < bytes.count, !Self.isSpace(bytes[i]), bytes[i] != 62 { i += 1 }
                    value = from..<i
                }
            }
            if key.count <= 10, attributes.count < 40, ["type", "itemprop", "itemtype", "content"].contains(word(key)) {
                attributes.append((word(key), String(decoding: bytes[value.lowerBound..<min(value.upperBound, value.lowerBound + 2000)], as: UTF8.self)))
            }
        }
        at = min(i + 1, bytes.count)
        return Tag(name: name, isClosing: isClosing, attributes: attributes)
    }

    /// What is in the script or style element that just began. Afterwards the scanner is behind it.
    mutating func skip(to name: String) -> ArraySlice<UInt8> {
        let start = at
        while at < bytes.count, !(bytes[at] == 60 && has("</" + name, at: at)) { at += 1 }
        return bytes[start..<at]
    }

    /// What is in the element that just began, up to its own end tag. Short, as one ingredient or name is.
    func content(of name: String) -> ArraySlice<UInt8> {
        let end = min(at + 4000, bytes.count)
        var depth = 0
        var i = at
        while i < end {
            if bytes[i] == 60 {
                if has("</" + name, at: i) {
                    if depth == 0 { return bytes[at..<i] }
                    depth -= 1
                } else if has("<" + name, at: i), i + 1 + name.utf8.count < end, !Self.isLetter(bytes[i + 1 + name.utf8.count]) {
                    if name == "li" { return bytes[at..<i] }  // a list item needs no end tag
                    depth += 1
                }
            }
            i += 1
        }
        return bytes[at..<at]  // never ends, or is no single ingredient
    }
}
