import Foundation

/// How a recipe measures an ingredient.
enum IngredientUnit: Equatable, Sendable {
    /// Grams in one.
    case weight(Double)
    /// Milliliters in one.
    case volume(Double)
    /// A piece or a pack: "clove", "can".
    case piece(String)

    var isPack: Bool {
        if case .piece(let name) = self { return Self.packs.contains(name) }
        return false
    }

    private static let packs: Set = ["can", "jar", "package", "bag", "box", "bottle", "carton", "container", "tub", "block", "envelope"]
    static let cup = 236.6

    /// A lone T is a tablespoon and a lone t a teaspoon.
    static func named(_ word: String) -> IngredientUnit? {
        if word == "T" { return .volume(14.79) }
        return all[word.lowercased()]
    }

    private static let all: [String: IngredientUnit] = {
        var out: [String: IngredientUnit] = [:]
        func add(_ unit: IngredientUnit, _ names: String) { for name in names.split(separator: " ") { out[String(name)] = unit } }
        add(.volume(cup), "cup cups c")
        add(.volume(14.79), "tablespoon tablespoons tbsp tbsps tbs tbl tblsp")
        add(.volume(4.93), "teaspoon teaspoons tsp tsps t")
        add(.volume(29.57), "floz")
        add(.volume(473), "pint pints pt pts")
        add(.volume(946), "quart quarts qt qts")
        add(.volume(3785), "gallon gallons gal")
        add(.volume(1), "ml mls milliliter milliliters millilitre millilitres")
        add(.volume(10), "cl")
        add(.volume(100), "dl deciliter deciliters")
        add(.volume(1000), "l liter liters litre litres")
        add(.volume(0.31), "pinch pinches")
        add(.volume(0.62), "dash dashes")
        add(.volume(118), "handful handfuls")
        add(.weight(1), "g gr gram grams gm gms grm gramme grammes")
        add(.weight(1000), "kg kgs kilo kilos kilogram kilograms")
        add(.weight(0.001), "mg")
        add(.weight(28.35), "oz ozs ounce ounces")
        add(.weight(453.6), "lb lbs pound pounds")
        for (name, names) in [
            ("can", "can cans tin tins"), ("jar", "jar jars"), ("package", "package packages pkg pkgs packet packets pack packs"),
            ("bag", "bag bags"), ("box", "box boxes"), ("bottle", "bottle bottles"), ("carton", "carton cartons"),
            ("container", "container containers"), ("tub", "tub tubs"), ("block", "block blocks"), ("envelope", "envelope envelopes sachet sachets"),
            ("clove", "clove cloves"), ("slice", "slice slices"), ("stick", "stick sticks"), ("head", "head heads"),
            ("bunch", "bunch bunches"), ("stalk", "stalk stalks rib ribs"), ("sprig", "sprig sprigs"), ("leaf", "leaf leaves"),
            ("piece", "piece pieces"), ("fillet", "fillet fillets filet filets"), ("ear", "ear ears"),
        ] { add(.piece(name), names) }
        return out
    }()
}

/// One line of an ingredient list, taken apart: "2 (14 oz) cans black beans, drained".
public struct IngredientLine: Equatable, Sendable {
    enum Size: Equatable, Sendable { case small, medium, large, extraLarge }

    /// As written.
    public let text: String
    /// What it is, without amounts and how to cut it: "black beans". Empty when there is nothing to look for.
    public internal(set) var food = ""
    /// Nil when the line has no amount. The middle of a range.
    var count: Double?
    /// "2 to 3": the middle is used.
    var isRange = false
    var unit: IngredientUnit?
    var size: Size?
    /// What the line itself says everything weighs.
    var grams: Double?
    /// The same in milliliters, for "1 onion (about 1 cup)" and "1 (12 fl oz) can".
    var milliliters: Double?
    var isDrained = false
    /// From a can or a jar, which is another food than the fresh one.
    var isCanned = false
    /// "such as", "or", "about": there is some choice in it.
    var isLoose = false

    public init(_ raw: String) {
        text = PageText.line(raw, max: ImportedRecipe.maxLineLength)
        var reader = LineReader(text)
        read(&reader)
    }

    /// "For the sauce:", a title inside the list.
    public static func isHeading(_ line: String) -> Bool {
        let text = line.trimmingCharacters(in: .whitespaces).lowercased()
        guard text.rangeOfCharacter(from: .decimalDigits) == nil, text.rangeOfCharacter(from: .letters) != nil else { return false }
        return text.hasSuffix(":") || text == "ingredients" || text.hasPrefix("for the ") && !text.contains(",")
    }

    // MARK: Reading

    private mutating func read(_ r: inout LineReader) {
        r.skipBullets()
        // "For the dressing: 2 tbsp oil"
        if let colon = r.rest.firstIndex(of: ":"), r.rest.lowercased().hasPrefix("for the "), r.rest[..<colon].rangeOfCharacter(from: .decimalDigits) == nil {
            r.rest = r.rest[r.rest.index(after: colon)...]
            r.skipSpaces()
        }
        let juice = r.juiceOf()
        if let amount = r.quantity() {
            readAmount(amount, &r)
        } else if let unit = r.smallMeasure(where: { if case .volume(let ml) = $0 { return ml < 1 || ml == 118 } else { return false } }) {
            (count, self.unit) = (1, unit)  // "pinch of salt"
        } else if let found = r.amountAtEnd() {
            r = found.before  // "Flour - 200 g"
            var end = found.end
            if let amount = end.quantity() { readAmount(amount, &end) }
        }
        r.skipWord("of")
        readFood(r.rest)
        if let juice, !food.isEmpty { food += juice }
    }

    private mutating func readAmount(_ amount: LineReader.Quantity, _ r: inout LineReader) {
        count = amount.value
        isRange = amount.isRange
        _ = r.take("x") || r.take("×")
        if r.skipInches() { count = 1 }  // "2-inch piece of ginger"
        var each = r.packSize()
        while let size = r.size() { self.size = size }
        _ = r.skipInches()
        if each == nil { each = r.packSize() }
        unit = r.unit()
        if let unit {
            if unit.isPack || each == nil { each = each ?? (unit.isPack ? r.packSize() : nil) }
            switch unit {
            case .weight(let one):
                grams = amount.value * one
                if let more = r.more(), case .weight(let g) = more.unit { grams! += more.value * g }
            case .volume(let one):
                milliliters = amount.value * one
                if let more = r.more(), case .volume(let ml) = more.unit { milliliters! += more.value * ml }
            case .piece:
                break
            }
            // "400 ml tin coconut milk"
            var pack: IngredientUnit? = unit
            if !unit.isPack { pack = r.unit(where: \.isPack) }
            isCanned = pack == .piece("can") || pack == .piece("jar")
            // "7 oz / 200 g": the weight wins, and the first one of two.
            if let same = r.sameAmount(), case .weight(let g) = same.unit, grams == nil { grams = same.value * g }
        }
        switch each?.unit {
        case .weight(let g)?: grams = grams ?? amount.value * each!.value * g
        case .volume(let ml)?: milliliters = milliliters ?? amount.value * each!.value * ml
        default: break
        }
    }

    private mutating func readFood(_ rest: Substring) {
        let lower = rest.lowercased()
        if lower.contains("canned") { isCanned = true }
        isDrained = lower.contains("drained")
        isLoose = lower.contains(" or ") || lower.contains("such as")
        // What is in brackets or after a comma may say the weight: "(about 200 g)", ", about 6 oz each".
        let (outside, inside) = Self.brackets(rest)
        let notes = inside + outside.split(separator: ",").dropFirst().map(String.init)
        for note in notes where grams == nil {
            var reader = LineReader(note)
            guard let amount = reader.quantity(), let noteUnit = reader.unit() else { continue }
            let isEach = note.lowercased().contains("each") || unit?.isPack == true
            let factor = isEach ? count ?? 1 : 1
            switch noteUnit {
            case .weight(let g): grams = amount.value * g * factor
            case .volume(let ml): if milliliters == nil { milliliters = amount.value * ml * factor }
            case .piece: break
            }
        }
        food = IngredientName.food(in: outside)
        if lower.contains("juice"), ["lemon", "lemons", "lime", "limes", "orange", "oranges"].contains(food.lowercased()), unit == nil {
            food += " juice"  // "2 lemons, juiced"
        }
    }

    private static func brackets(_ text: Substring) -> (outside: String, inside: [String]) {
        var outside = "", inside: [String] = [], current = "", depth = 0
        for character in text {
            switch character {
            case "(", "[": depth += 1
            case ")", "]":
                if depth == 1 { inside.append(current); current = "" }
                depth = max(depth - 1, 0)
            default:
                if depth > 0 { current.append(character) } else { outside.append(character) }
            }
        }
        return (outside, depth > 0 ? inside + [current] : inside)
    }
}

/// Reads amounts and units from the front of a line.
struct LineReader {
    struct Quantity { var value: Double; var isRange = false }

    var rest: Substring

    init(_ text: String) {
        var out = ""
        for character in text {
            if let fraction = Self.fractions[character] { out += " " + fraction } else {
                switch character {
                case "–", "—", "‐", "‑", "−": out.append("-")
                case "⁄": out.append("/")
                case "’": out.append("'")
                default: out.append(character)
                }
            }
        }
        rest = out[...]
        skipSpaces()
    }

    private static let fractions: [Character: String] = [
        "½": "1/2", "¼": "1/4", "¾": "3/4", "⅓": "1/3", "⅔": "2/3", "⅛": "1/8", "⅜": "3/8", "⅝": "5/8", "⅞": "7/8",
        "⅕": "1/5", "⅖": "2/5", "⅗": "3/5", "⅘": "4/5", "⅙": "1/6", "⅚": "5/6",
    ]
    private static let numbers: [String: Double] = [
        "a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "half": 0.5, "quarter": 0.25, "couple": 2, "dozen": 12,
    ]

    // MARK: Small steps

    mutating func skipSpaces() { rest = rest.drop(while: \.isWhitespace) }

    mutating func skipBullets() {
        rest = rest.drop { $0.isWhitespace || "•·-*▢□☐✓✔◦▪‣●○–".contains($0) }
    }

    /// Takes this if it's next, whatever its case. A word must end there.
    mutating func take(_ word: String) -> Bool {
        guard rest.prefix(word.count).lowercased() == word else { return false }
        let after = rest.dropFirst(word.count)
        if word.last?.isLetter == true, let next = after.first, next.isLetter { return false }
        rest = after
        skipSpaces()
        return true
    }

    mutating func skipWord(_ word: String) { _ = take(word) }

    private func word() -> Substring { rest.prefix { $0.isLetter } }

    private mutating func skipAbout() {
        for word in ["about", "approximately", "approx.", "approx", "around", "roughly", "ca.", "scant", "generous", "heaping", "heaped",
                     "~", "level", "at least", "up to", "+"] where take(word) {}
    }

    // MARK: Numbers

    private mutating func digits() -> Double? {
        let found = rest.prefix { $0.isASCII && $0.isNumber }
        guard !found.isEmpty, found.count <= 6, let value = Double(found) else { return nil }
        rest = rest.dropFirst(found.count)
        return value
    }

    /// "1/2"
    private mutating func fraction() -> Double? {
        let start = rest
        if let top = digits() {
            skipSpaces()
            if rest.first == "/" {
                rest = rest.dropFirst()
                skipSpaces()
                if let bottom = digits(), bottom > 0, bottom <= 64, top < bottom * 20 { return top / bottom }
            }
        }
        rest = start
        return nil
    }

    private mutating func number() -> Double? {
        let start = rest
        if let value = fraction() { return value }
        if let whole = digits() {
            if let mark = rest.first, mark == "." || mark == "," {
                let decimals = rest.dropFirst().prefix { $0.isASCII && $0.isNumber }
                if !decimals.isEmpty, decimals.count <= 6 {
                    rest = rest.dropFirst(1 + decimals.count)
                    if mark == ",", decimals.count == 3, whole > 0 { return whole * 1000 + (Double(decimals) ?? 0) }
                    return Double("\(Int(whole)).\(decimals)")
                }
            }
            // "1 1/2", "1-1/2", "1 and 1/2"
            let afterWhole = rest
            for joint in ["-", "and", "&", "+", ""] {
                rest = afterWhole
                skipSpaces()
                guard joint.isEmpty || take(joint) else { continue }
                if let part = fraction(), part < 1 { return whole + part }
            }
            rest = afterWhole
            return whole
        }
        if rest.first == ".", rest.dropFirst().first?.isNumber == true {
            rest = rest.dropFirst()
            let decimals = rest.prefix { $0.isASCII && $0.isNumber }
            rest = rest.dropFirst(decimals.count)
            return Double("0." + decimals.prefix(6))
        }
        // "two", "half a", "a dozen"
        let name = word().lowercased()
        guard let value = Self.numbers[name] else { return nil }
        rest = rest.dropFirst(name.count)
        skipSpaces()
        if value == 1 {
            for (next, factor) in [("half", 0.5), ("quarter", 0.25), ("dozen", 12.0), ("couple", 2.0)] where take(next) {
                _ = take("of")
                return factor
            }
            if name.count <= 2, ["few", "little", "bit", "drizzle", "splash", "knob", "generous"].contains(word().lowercased()) {
                rest = start  // no amount anyone could weigh
                return nil
            }
        } else if name == "half" || name == "quarter" {
            _ = take("of")
            _ = take("a") || take("an")
        }
        return value
    }

    mutating func quantity() -> Quantity? {
        let start = rest
        skipAbout()
        guard let first = number() else { rest = start; return nil }
        if rest.first == "%" { rest = start; return nil }  // "2% milk"
        let afterFirst = rest
        skipSpaces()
        if take("dozen") { return Quantity(value: first * 12) }
        for joint in ["-", "to", "or"] where take(joint) {
            // "1 - 14 oz can" is one can, not a range.
            if let second = number(), second > first, second <= first * 4, rest.first != "%" {
                skipSpaces()
                return Quantity(value: (first + second) / 2, isRange: true)
            }
            break
        }
        rest = afterFirst
        skipSpaces()
        return Quantity(value: first)
    }

    // MARK: Units

    mutating func unit(where isWanted: (IngredientUnit) -> Bool = { _ in true }) -> IngredientUnit? {
        let start = rest
        for _ in 0..<2 where rest.first == "-" || rest.first?.isWhitespace == true { rest = rest.dropFirst() }
        for fluid in ["fl. oz", "fl.oz", "fl oz", "fluid ounces", "fluid ounce", "fluid oz"] where take(fluid) {
            if rest.first == "." { rest = rest.dropFirst() }
            skipSpaces()
            if isWanted(.volume(29.57)) { return .volume(29.57) }
        }
        let name = word()
        guard let unit = IngredientUnit.named(String(name)), isWanted(unit) else { rest = start; return nil }
        rest = rest.dropFirst(name.count)
        if rest.first == "." { rest = rest.dropFirst() }
        skipSpaces()
        // "clove" and "can" need something after them, or they are the food itself ("2 tsp cloves").
        if case .piece = unit, rest.isEmpty { rest = start; return nil }
        skipWord("of")
        return unit
    }

    /// "small handful of basil", "pinch of salt"
    mutating func smallMeasure(where isWanted: (IngredientUnit) -> Bool) -> IngredientUnit? {
        let start = rest
        _ = size()
        if let unit = unit(where: isWanted) { return unit }
        rest = start
        return nil
    }

    mutating func size() -> IngredientLine.Size? {
        for (name, size) in [("extra-large", IngredientLine.Size.extraLarge), ("extra large", .extraLarge), ("large", .large), ("lg", .large),
                             ("big", .large), ("medium", .medium), ("med", .medium), ("small", .small)] where take(name) {
            if rest.first == "." || rest.first == "," { rest = rest.dropFirst() }
            skipSpaces()
            return size
        }
        skipAbout()
        return nil
    }

    /// "9-inch": how wide it is doesn't say what it weighs.
    mutating func skipInches() -> Bool {
        let start = rest
        _ = number()
        for mark in ["-inch", "inches", "inch", "-in.", "in.", "\"", "-cm", "cm"] where take(mark) {
            skipSpaces()
            return true
        }
        rest = start
        return false
    }

    /// The size of a pack or piece after how many there are: "(14.5 oz)", "14-ounce".
    mutating func packSize() -> (value: Double, unit: IngredientUnit)? {
        let start = rest
        _ = take("-")
        let inBrackets = take("(")
        if let size = quantity() {
            if let unit = unit(where: { if case .piece = $0 { return false } else { return true } }) {
                if inBrackets {
                    guard let close = rest.firstIndex(of: ")") else { rest = start; return nil }
                    rest = rest[rest.index(after: close)...]
                    skipSpaces()
                }
                _ = take("each")
                return (size.value, unit)
            }
        }
        rest = start
        return nil
    }

    /// "1 cup plus 2 tablespoons"
    mutating func more() -> (value: Double, unit: IngredientUnit)? {
        let start = rest
        if take("plus") || take("+") || take("and") || take("&"), let amount = quantity(), let unit = unit() { return (amount.value, unit) }
        rest = start
        return nil
    }

    /// The same amount in other units: "/ 200 g", "(200 g)".
    mutating func sameAmount() -> (value: Double, unit: IngredientUnit)? {
        let start = rest
        if take("/") || take("|"), let amount = quantity(), let unit = unit() { return (amount.value, unit) }
        rest = start
        return rest.first == "(" ? packSize() : nil
    }

    // MARK: Other ways to write it

    /// "Juice of 1 lemon": the ending for the food.
    mutating func juiceOf() -> String? {
        let start = rest
        _ = take("the")
        if take("freshly") || take("fresh") {}
        for (start, ending) in [("juice of", " juice"), ("juice from", " juice"), ("zest of", " zest"), ("zest from", " zest")] where take(start) { return ending }
        rest = start
        return nil
    }

    /// "Flour - 200 g", "Butter: 50g": what comes before the amount, and the amount itself.
    func amountAtEnd() -> (before: LineReader, end: LineReader)? {
        var i = rest.startIndex
        while i < rest.endIndex {
            let isStart = rest[i].isNumber && (i == rest.startIndex || !rest[rest.index(before: i)].isNumber && !rest[rest.index(before: i)].isLetter)
            if isStart {
                var end = self
                end.rest = rest[i...]
                let start = end
                if end.quantity() != nil, end.unit() != nil || end.rest.isEmpty, end.rest.allSatisfy({ !$0.isLetter && !$0.isNumber }) {
                    var before = self
                    before.rest = rest[..<i]
                    while let last = before.rest.last, !last.isLetter { before.rest = before.rest.dropLast() }
                    return (before, start)
                }
                return nil
            }
            i = rest.index(after: i)
        }
        return nil
    }
}
