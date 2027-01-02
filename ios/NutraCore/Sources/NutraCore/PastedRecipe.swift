import Foundation

extension ImportedRecipe {
    /// A recipe someone copied as text: one ingredient per line, maybe with a name, servings and steps around them.
    public init(pasted text: String) {
        let all = text.unicodeScalars.prefix(50_000).split { CharacterSet.newlines.contains($0) }
            .map { PageText.line(String($0), max: Self.maxLineLength) }
        // Empty lines count for telling a name from an ingredient, so look at those in the text itself.
        let firstIsApart = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            .dropFirst().first.map { $0.prefix { $0 != "\n" }.allSatisfy(\.isWhitespace) } ?? false
        var lines = all.filter { !$0.isEmpty }
        func label(_ line: String) -> String { line.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted) }

        // "Serves 4", "Makes about 12", "4 servings"
        let words: Set = ["serves", "servings", "serving", "makes", "yield", "yields", "portions"]
        func isServings(_ line: String) -> Bool {
            let parts = line.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0 != "about" }
            guard parts.count >= 2 else { return false }
            return words.contains(parts[0]) && Int(parts[1]) != nil || parts.count == 2 && Int(parts[0]) != nil && words.contains(parts[1])
        }
        let servings = lines.first(where: isServings).flatMap { RecipePage.servings([$0]) }
        let nameIsFirst = firstIsApart || lines.count > 1 && isServings(lines[1])
        lines.removeAll(where: isServings)
        if let end = lines.firstIndex(where: {
            ["instructions", "directions", "method", "steps", "preparation", "how to make it"].contains(label($0))
        }) { lines = Array(lines[..<end]) }

        var name: String?
        if let heading = lines.firstIndex(where: { label($0) == "ingredients" }) {
            name = heading > 0 ? lines[0] : nil
            lines = Array(lines[(heading + 1)...])
        } else if nameIsFirst, lines.count > 1, let first = lines.first?.first, !first.isNumber {  // "2 cups flour" isn't a name, "Mom's 7UP cake" is
            name = lines.removeFirst()
        }
        self.init(name: name, servings: servings, lines: lines)
    }
}
