import Foundation

/// The pieces of text that stand beside each other on a label, left to right.
struct LabelRow {
  struct Cell {
    var text: String
    var minX: Double
    var maxX: Double
    var y: Double
    var height: Double

    /// Where the character at `offset` (UTF-16) is, as if all were equally wide.
    func x(at offset: Int) -> Double { minX + (maxX - minX) * Double(offset) / Double(max(text.utf16.count, 1)) }
  }

  enum Kind: Equatable { case nutrient(LabelNutrient), energy, salt, other }

  private(set) var cells: [Cell]
  let text: String

  init(_ cells: [Cell]) {
    self.cells = cells.sorted { $0.minX < $1.minX }
    text = self.cells.map(\.text).joined(separator: " ")
  }

  var whole: NSRange { NSRange(location: 0, length: text.utf16.count) }

  func x(at offset: Int) -> Double {
    var start = 0
    for cell in cells {
      let end = start + cell.text.utf16.count
      if offset <= end { return cell.x(at: offset - start) }
      start = end + 1
    }
    return cells.last?.maxX ?? 0
  }

  // MARK: Names

  /// The first group that matches names the line. `other` lines are only there to end the one before: "Includes 10g
  /// Added Sugars" after "Total Sugars 12g", or vitamins on a wide label.
  private static let names = TextPattern(#"(?i)(?<![\p{L}\p{N}])(?:"# + [
    #"(calories\s+from\s+(?:\w+\s+)?fat|fat\s+cal(?:orie)?s?|trans(?:\s*fat)?|(?:poly|mono)?-?unsaturated(?:\s*fat)?|(?:poly|mono)unsaturates|cholest\w*\.?|choles\.?|vitamin(?:\s+\w{1,3}\b)?|vit\.?\s*\w|calcium|iron|magnesium|zinc|added\s+sugars?|includes?|incl\.?|sugar\s+alcohols?|polyols|starch|erythritol|(?:in)?soluble\s+fib(?:er|re)|omega\S*|caffeine|thiamin\w*|riboflavin|niacin|folate|folic\s+acid|biotin|ingredients|serving\s*size|servings?\s+per)"#,
    #"((?:of\s+which\s+)?(?:saturated\s*fat(?:ty\s+acids)?|sat\.?\s*fat|saturates|saturated))"#,
    #"(total\s*fat|fats?)"#,
    #"(calories|energy)"#,
    #"(sodium)"#,
    #"(salt(?:\s+equivalent)?)"#,
    #"((?:dietary\s*|total\s+)?fib(?:er|re))"#,
    #"((?:of\s+which\s+)?(?:total\s*)?sugars?)"#,
    #"((?:total\s*)?carb(?:ohydrate)?s?\.?)"#,
    #"(protein)"#,
    #"(potassium|potas\.?)"#,
    #"(phosphorus|phos\.?)"#,
  ].joined(separator: "|") + #")(?![\p{L}])"#)
  private static let kinds: [Kind] = [.other, .nutrient(.saturatedFat), .nutrient(.fat), .energy, .nutrient(.sodium), .salt, .nutrient(.fiber),
                                      .nutrient(.sugar), .nutrient(.carbs), .nutrient(.protein), .nutrient(.potassium), .nutrient(.phosphorus)]

  /// Each name in this row with the text that follows it, up to the next name.
  func segments() -> [(kind: Kind, range: NSRange)] {
    let hits = Self.names.matches(text)
    return hits.enumerated().compactMap { i, hit in
      guard let kind = Self.kinds.indices.first(where: { hit[$0 + 1] != nil }) else { return nil }
      let start = hit.range.location + hit.range.length
      let end = i + 1 < hits.count ? hits[i + 1].range.location : text.utf16.count
      return (Self.kinds[kind], NSRange(location: start, length: end - start))
    }
  }

  // MARK: Rows

  /// The notes under a label name nutrients too, with daily limits rather than what is in the food.
  private static let footnote = TextPattern(
    #"(?i)daily\s+values?\s+(?:\(dv\)\s+)?(?:are|tells?|may|is)\b|calories\s+a\s+day|[,.]000\s+calorie|calories\s+per\s+gram|(?:average|typical)\s+adult|nutrition\s+advice"#)

  static func rows(of texts: [LabelText]) -> [LabelRow] {
    // A tilted photo: shift everything by the usual slope of the longer lines.
    let slopes = texts.filter { $0.maxX - $0.minX > 0.15 }.map { ($0.rightY - $0.leftY) / ($0.maxX - $0.minX) }.sorted()
    let slope = slopes.isEmpty ? 0 : slopes[slopes.count / 2]
    var cells = texts.map { t in
      Cell(text: LabelWords.fix(t.text), minX: t.minX, maxX: max(t.maxX, t.minX),
           y: (t.leftY + t.rightY) / 2 - slope * (t.minX + t.maxX) / 2, height: max(t.height, 0.001))
    }
    for note in cells where !footnote.matches(note.text).isEmpty {
      cells.removeAll { $0.y >= note.y - note.height / 4 && $0.maxX > note.minX && $0.minX < note.maxX }
    }
    var rows: [[Cell]] = []
    for cell in cells.sorted(by: { $0.y < $1.y }) {
      // The closest row whose text it overlaps by enough; nothing beside it can overlap it sideways.
      let fits = rows.indices.reversed().prefix(4).filter { i in
        rows[i].allSatisfy { abs($0.y - cell.y) < 0.6 * min($0.height, cell.height) && ($0.maxX <= cell.minX + 0.02 || $0.minX >= cell.maxX - 0.02) }
      }
      if let row = fits.min(by: { abs(rows[$0][0].y - cell.y) < abs(rows[$1][0].y - cell.y) }) { rows[row].append(cell) } else { rows.append([cell]) }
    }
    return rows.map(LabelRow.init)
  }
}

/// Puts right the words of a label that came out slightly wrong: "Sodiurn", "Prote1n", "Tota1 Fat8g".
enum LabelWords {
  private static let vocabulary = ["calories", "energy", "total", "saturated", "saturates", "unsaturated", "polyunsaturated", "monounsaturated",
                                   "cholesterol", "sodium", "carbohydrate", "carbohydrates", "dietary", "fiber", "fibre", "sugar", "sugars",
                                   "includes", "protein", "potassium", "phosphorus", "calcium", "vitamin", "serving", "servings", "container"]
  private static let word = TextPattern(#"[\p{L}0-9|]{5,}"#)
  private static let glued = TextPattern(#"(\p{L}{3,})(\d)"#)
  private static let gluedPercent = TextPattern(#"(?i)(\d\s*m?g)(\d)"#)

  static func fix(_ text: String) -> String {
    let out = NSMutableString(string: text)
    for hit in word.matches(text).reversed() {
      if let better = correct(hit.text) { out.replaceCharacters(in: hit.range, with: better) }
    }
    return gluedPercent.replace(glued.replace(out as String, with: "$1 $2"), with: "$1 $2")
  }

  /// Nil to leave the word as it is.
  private static func correct(_ word: String) -> String? {
    let lower = word.lowercased()
    if vocabulary.contains(lower) { return nil }
    // "Protein8g": the number must survive.
    if let digit = lower.firstIndex(where: \.isNumber), vocabulary.contains(String(lower[..<digit])) { return nil }
    guard lower.filter(\.isLetter).count >= 4 else { return nil }
    let letters = String(lower.map { ["0": "o", "1": "i", "5": "s", "|": "l"][$0] ?? $0 }).replacingOccurrences(of: "rn", with: "m")
    let best = vocabulary.map { ($0, distance(Array(letters), Array($0))) }.min { $0.1 < $1.1 }
    guard let best, best.1 <= (best.0.count >= 8 ? 2 : 1) else { return nil }
    return best.0
  }

  private static func distance(_ a: [Character], _ b: [Character]) -> Int {
    if abs(a.count - b.count) > 2 { return 3 }
    var row = Array(0...b.count)
    for i in a.indices {
      var diagonal = row[0]
      row[0] = i + 1
      for j in b.indices {
        let next = min(row[j] + 1, row[j + 1] + 1, diagonal + (a[i] == b[j] ? 0 : 1))
        diagonal = row[j + 1]
        row[j + 1] = next
      }
    }
    return row[b.count]
  }
}

/// NSRegularExpression with less typing: Swift's own Regex has no lookbehind on iOS 17.
struct TextPattern: @unchecked Sendable {  // NSRegularExpression is immutable
  struct Match {
    let range: NSRange
    let groups: [String?]
    var text: String { groups[0] ?? "" }
    subscript(_ group: Int) -> String? { groups[group] }
  }

  private let expression: NSRegularExpression

  init(_ pattern: String) { expression = try! NSRegularExpression(pattern: pattern) }  // constant patterns, run by the tests

  func matches(_ text: String) -> [Match] {
    let whole = text as NSString
    return expression.matches(in: text, range: NSRange(location: 0, length: whole.length)).map { hit in
      Match(range: hit.range, groups: (0..<hit.numberOfRanges).map { i in
        let range = hit.range(at: i)
        return range.location == NSNotFound ? nil : whole.substring(with: range)
      })
    }
  }

  func first(_ text: String) -> Match? { matches(text).first }

  func replace(_ text: String, with template: String) -> String {
    expression.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template)
  }
}
