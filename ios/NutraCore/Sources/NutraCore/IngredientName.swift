import Foundation

/// Words of an ingredient's name, to look it up and compare it.
enum IngredientName {
    /// How it's cut, its size or its freshness: none of these make it another food. "Cooked", "dried", "canned" and
    /// "salted" do, so they are not here.
    private static let describing: Set<String> = [
        "fresh", "freshly", "finely", "coarsely", "roughly", "thinly", "thickly", "lightly", "very", "chopped", "diced", "minced", "sliced",
        "grated", "shredded", "crushed", "cubed", "halved", "quartered", "torn", "crumbled", "mashed", "julienned", "shaved", "slivered",
        "peeled", "seeded", "deseeded", "cored", "trimmed", "stemmed", "rinsed", "washed", "pitted", "drained", "melted", "softened",
        "chilled", "cold", "warm", "lukewarm", "packed", "loosely", "firmly", "tightly", "heaping", "heaped", "scant", "level", "generous",
        "large", "medium", "small", "extra-large", "big", "thick", "thin", "ripe", "organic", "free-range", "boneless", "skinless", "raw",
        "uncooked", "optional", "divided", "beaten", "sifted", "good", "quality", "good-quality", "your", "favorite", "favourite", "store-bought",
        "homemade", "the", "a", "an", "of", "each", "about", "extra", "plain", "medium-sized", "bite-sized", "room", "temperature", "additional",
    ]

    /// These do change what it is, but a comma after them doesn't end the name: "bone-in, skin-on chicken thighs".
    private static let unfinished: Set<String> = describing.union(["bone-in", "skin-on", "low-sodium", "low-fat", "unsalted", "dry", "dried", "frozen", "canned"])

    /// "boneless, skinless chicken breasts, cut into strips" is "boneless skinless chicken breasts".
    static func food(in text: String) -> String {
        var kept: [String] = []
        for piece in text.split(whereSeparator: { $0 == "," || $0 == ";" }) {
            var name = String(piece)
            for stop in [" to taste", " as needed", " for ", " cut ", " plus ", " + ", " such as ", " like ", " at room ", " - ", " preferably ",
                         " if ", " from ", " about ", " until ", "*"] {
                if let range = (" " + name + " ").lowercased().range(of: stop) {
                    let padded = " " + name + " "
                    let offset = padded.lowercased().distance(from: padded.lowercased().startIndex, to: range.lowerBound)
                    name = String(padded.prefix(offset))
                }
            }
            name = firstChoice(name.trimmingCharacters(in: .whitespaces))
            guard !name.isEmpty else { if kept.isEmpty { continue } else { break } }
            kept.append(name)
            if !words(name).allSatisfy(unfinished.contains) { break }
        }
        let name = kept.joined(separator: " ").trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        return words(name).allSatisfy(describing.contains) ? "" : String(name.prefix(100))
    }

    /// "butter or margarine" is butter; "red or white onion" is a red onion.
    private static func firstChoice(_ name: String) -> String {
        guard let or = name.range(of: " or ", options: .caseInsensitive) else { return name }
        let first = String(name[..<or.lowerBound])
        let rest = name[or.upperBound...].split(separator: " ")
        if IngredientFoods.exact(first) != nil || first.isEmpty { return first }
        let bare = words(first).filter { !describing.contains($0) }
        if bare.isEmpty { return rest.joined(separator: " ") }
        return bare.count == 1 && rest.count > 1 ? first + " " + rest[rest.count - 1] : first
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split { !$0.isLetter && !$0.isNumber && $0 != "-" && $0 != "'" && $0 != "%" }.map(String.init)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-'")) }.filter { !$0.isEmpty }
    }

    /// One form for one and for many: "tomatoes" and "tomato".
    static func singular(_ word: String) -> String {
        if word.count < 4 || word.hasSuffix("ss") || ["hummus", "asparagus", "couscous", "molasses", "swiss", "citrus"].contains(word) { return word }
        if word == "leaves" { return "leaf" }
        if word == "halves" { return "half" }
        if word.hasSuffix("ies") { return word.dropLast(3) + "y" }
        if word.hasSuffix("oes") || word.hasSuffix("ches") || word.hasSuffix("shes") { return String(word.dropLast(2)) }
        return word.hasSuffix("s") ? String(word.dropLast()) : word
    }

    /// For comparing: without the words that only describe, unless that is all there is.
    static func key(_ text: String, keepingAll: Bool = false) -> String {
        let all = words(text.replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "&", with: " and "))
        let bare = keepingAll ? all : all.filter { !describing.contains($0) }
        return (bare.isEmpty ? all : bare).map(singular).joined(separator: " ")
    }
}
