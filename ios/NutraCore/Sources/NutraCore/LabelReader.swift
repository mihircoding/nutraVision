import Foundation

/// A piece of text found in a photo. Positions run from 0 to 1 from the top left; `leftY` and `rightY` are the middle
/// of its left and right edge, which differ when the photo is tilted.
public struct LabelText: Equatable, Sendable {
  public var text: String
  public var minX: Double
  public var maxX: Double
  public var leftY: Double
  public var rightY: Double
  public var height: Double

  public init(_ text: String, minX: Double, maxX: Double, leftY: Double, rightY: Double, height: Double) {
    self.text = text
    self.minX = minX
    self.maxX = maxX
    self.leftY = leftY
    self.rightY = rightY
    self.height = height
  }
}

/// Reads a Nutrition Facts label (US, old and new) or a UK/EU nutrition table in English from the text in a photo.
/// Text recognition slips: it reads 0 as O, g as 9, and drops units and decimal points. What can be put right safely is;
/// anything doubtful is left out, so that the person types it instead of trusting a wrong number.
public enum LabelReader {
  /// Nil when this doesn't look like a nutrition label.
  public static func read(_ texts: [LabelText]) -> LabelReading? {
    let rows = LabelRow.rows(of: texts)
    var found: [LabelNutrient: [Amount]] = [:]
    var saltInstead: [Amount] = []
    var bases: [(basis: LabelReading.Basis, x: Double)] = []
    var reading = LabelReading(columns: [])
    var kilojoules: [Amount] = []
    var lastWasEnergy = false

    for (index, row) in rows.enumerated() {
      for match in headers(in: row) where !bases.contains(where: { $0.basis == match.basis }) { bases.append(match) }
      readServing(row, next: index + 1 < rows.count ? rows[index + 1] : nil, into: &reading)

      let segments = row.segments()
      // "Energy 1046 kJ" can have its kcal on the next line, without a name of its own.
      if segments.isEmpty, lastWasEnergy, found[.calories] == nil {
        let kcal = energy(in: row, row.whole, needsUnit: true).kcal
        if !kcal.isEmpty { found[.calories] = kcal }
      }
      lastWasEnergy = false
      for segment in segments {
        switch segment.kind {
        case .other: continue
        case .energy:
          lastWasEnergy = true
          let (kcal, kj) = energy(in: row, segment.range, needsUnit: false)
          if found[.calories] == nil, !kcal.isEmpty { found[.calories] = kcal }
          if kilojoules.isEmpty { kilojoules = kj }
          if found[.calories] == nil, kj.isEmpty, let big = loneNumber(near: index, in: rows) { found[.calories] = [big] }
        case .salt:
          if saltInstead.isEmpty { saltInstead = amounts(of: .fat, in: row, segment.range).map { Amount(value: $0.value * 400, x: $0.x) } }
        case .nutrient(let nutrient):
          guard found[nutrient] == nil else { continue }
          let values = amounts(of: nutrient, in: row, segment.range)
          if !values.isEmpty { found[nutrient] = values }
        }
      }
    }
    if found[.calories] == nil, !kilojoules.isEmpty {
      found[.calories] = kilojoules.map { Amount(value: ($0.value / 4.184).rounded(), x: $0.x) }
    }
    if found[.sodium] == nil, !saltInstead.isEmpty { found[.sodium] = saltInstead }  // 1 g of salt is 0.4 g of sodium
    guard found.count >= 3 else { return nil }

    reading.columns = columns(found, bases: bases.sorted { $0.x < $1.x })
    for i in reading.columns.indices { dropImpossible(&reading.columns[i], in: reading) }
    return reading
  }

  struct Amount { var value: Double; var x: Double; var hadUnit = true }

  // MARK: Columns

  private static func columns(_ found: [LabelNutrient: [Amount]], bases: [(basis: LabelReading.Basis, x: Double)]) -> [LabelReading.Column] {
    // Without two headings, a unitless number after one with a unit is a daily value that lost its % sign.
    let found = bases.count >= 2 ? found : found.mapValues { list in
      list.first!.hadUnit ? list.filter(\.hadUnit) : list
    }
    let pairs = found.values.filter { $0.count >= 2 }
    guard pairs.count >= (bases.count >= 2 ? 1 : 3) else {
      let values = found.compactMapValues { $0.first }
      let x = values.values.map(\.x).reduce(0, +) / Double(max(values.count, 1))
      let basis = bases.min { abs($0.x - x) < abs($1.x - x) }?.basis ?? .serving
      return [.init(basis: basis, values: values.mapValues(\.value))]
    }
    let left = pairs.map { $0[0].x }.reduce(0, +) / Double(pairs.count)
    let right = pairs.map { $0[1].x }.reduce(0, +) / Double(pairs.count)
    var split: [[LabelNutrient: Double]] = [[:], [:]]
    for (nutrient, list) in found {
      if list.count >= 2 {
        split[0][nutrient] = list[0].value
        split[1][nutrient] = list[1].value
      } else {
        // One of the two wasn't read: its place says which.
        split[abs(list[0].x - left) <= abs(list[0].x - right) ? 0 : 1][nutrient] = list[0].value
      }
    }
    // An unknown second column, such as cereal "with milk", is left out.
    guard bases.count >= 2 else { return [.init(basis: bases.first?.basis ?? .serving, values: split[0])] }
    return [.init(basis: bases[0].basis, values: split[0]), .init(basis: bases[1].basis, values: split[1])]
  }

  /// A food can't hold more fat, carbs or protein than it weighs: a decimal point got lost.
  private static func dropImpossible(_ column: inout LabelReading.Column, in reading: LabelReading) {
    let weight = reading.serving(of: column).amount
    for (nutrient, value) in column.values {
      let tooHeavy = nutrient.unit == "g" && weight.map { value > $0 * (reading.servingUnit == "g" ? 1.05 : 1.5) } ?? false
      if tooHeavy || !nutrient.range.contains(value) { column.values[nutrient] = nil }
    }
  }

  private static let headerPatterns: [(TextPattern, (String) -> LabelReading.Basis)] = [
    (TextPattern(#"(?i)(?:\bper\s*1[0o]{2}\s*(ml|g|q|9)?(?![\p{L}\p{N}])|\b1[0o]{2}\s*(ml|g)\s+contains|^\s*1[0o]{2}\s*(ml|g)\s*$)"#),
     { $0.lowercased().contains("ml") ? .per100ml : .per100g }),
    (TextPattern(#"(?i)(?<!servings )(?<!serving )\bper\s+(?:container|package|pack|can|bottle|pouch|bag)\b"#), { _ in .container }),
    (TextPattern(#"(?i)\b(?:per|each)\s+(?!1[0o]{2}\b)(?:[\d/.,]+\s*(?:g|ml)\b|(?:[\d/.,]+\s*)?(?:serving|portion|slice|bar|biscuit|piece)\b)"#), { _ in .serving }),
  ]

  /// "Per serving", "Per container", "Per 100 g" above the numbers.
  private static func headers(in row: LabelRow) -> [(basis: LabelReading.Basis, x: Double)] {
    row.cells.flatMap { cell in
      headerPatterns.flatMap { pattern, basis in
        pattern.matches(cell.text).map { (basis($0.text), cell.x(at: $0.range.location + $0.range.length / 2)) }
      }
    }
  }

  // MARK: Serving size

  private static let servingSize = TextPattern(#"(?i)serving\s*size\s*[:.]?\s*(.*)$"#)
  private static let afterServing = TextPattern(#"(?i)\s*(?:about\s+)?(?:[\d.,]+\s+)?(?:servings?\s+per\b|amount\b|calories\b|nutrition\b).*$"#)
  /// The last weight in brackets, whose g is easily read as 9: "(559)".
  private static let bracketed = TextPattern(#"([0-9OoIl|]+(?:[.,][0-9Oo]+)?)\s*((?i:ml|g|q)|9)\s*\)"#)
  private static let weight = TextPattern(#"(?i)(?<![\d.,/])(\d+(?:[.,]\d+)?)\s*(ml|g)\b"#)
  private static let perWeight = TextPattern(#"(?i)\b(?:per|each|portion|serving)\b[^0-9]{0,25}(?<![\d.,/])(\d+(?:[.,]\d+)?)\s*(ml|g)\b"#)
  private static let countFirst = TextPattern(#"(?i)(\d+(?:[.,]\d+)?)\s*servings?\s+per\b"#)
  private static let countLast = TextPattern(#"(?i)servings?\s+per\s+\w+\D{0,10}(\d+(?:[.,]\d+)?)"#)

  private static func readServing(_ row: LabelRow, next: LabelRow?, into reading: inout LabelReading) {
    if reading.servingsPerContainer == nil,
       let count = (countFirst.first(row.text) ?? countLast.first(row.text))?[1].flatMap(number), count > 0 {
      reading.servingsPerContainer = count
    }
    if reading.servingDesc == nil, let match = servingSize.first(row.text) {
      var desc = afterServing.replace(match[1] ?? "", with: "")
      if desc.isEmpty, let next, next.segments().isEmpty { desc = afterServing.replace(next.text, with: "") }
      desc = desc.trimmingCharacters(in: .whitespaces)
      guard !desc.isEmpty else { return }
      if let hit = bracketed.matches(desc).last, let amount = hit[1].flatMap(number), amount > 0 {
        let unit = hit[2]?.lowercased() == "ml" ? "ml" : "g"
        reading.servingAmount = amount
        reading.servingUnit = unit
        desc = (desc as NSString).replacingCharacters(in: hit.range, with: "\(short(amount)) \(unit))")
      } else if let hit = weight.matches(desc).last, let amount = hit[1].flatMap(number), amount > 0 {
        reading.servingAmount = amount
        reading.servingUnit = hit[2]?.lowercased() == "ml" ? "ml" : "g"
      }
      reading.servingDesc = desc
    } else if reading.servingDesc == nil, reading.servingAmount == nil {
      // "Per 30 g serving", "Each slice (44 g)"
      for hit in row.cells.flatMap({ perWeight.matches($0.text) }) {
        guard let amount = hit[1].flatMap(number), amount > 0, amount != 100 else { continue }
        reading.servingAmount = amount
        reading.servingUnit = hit[2]?.lowercased() == "ml" ? "ml" : "g"
        reading.servingDesc = "1 serving (\(short(amount)) \(reading.servingUnit))"
        return
      }
    }
  }

  private static func short(_ value: Double) -> String {
    value == value.rounded() ? String(Int(min(value, 1e6))) : String(value)
  }

  // MARK: Amounts

  /// A number and its unit. Digits can come out as letters that look like them; `known` sorts those out.
  private static let amount = TextPattern(
    #"(?<![\p{L}\p{N}.,/])([0-9OoIl|SB]+(?:[.,][0-9OoIl|SB]+)?|[.,][0-9OoIl|SB]+)\s*((?i:kcal|cal|kj|mcg|µg|μg|ug|mg|mq|rng|ml|g|q)|m9)?(?![\p{L}\p{N}])(\s*(?:%|°/[oO0]))?"#)
  /// A unit beside the name, as in "Fat (g)": the numbers then stand alone, and a 9 is a 9.
  private static let unitFirst = TextPattern(#"(?i)^\s*[(,\[]?\s*(mg|g)\s*[)\]]?(?=[\s\d<.,]|$)"#)
  private static let loneNine = TextPattern(#"([0-9Oo])\s+9(?![\d.,\p{L}]|\s*%)"#)

  static func amounts(of nutrient: LabelNutrient, in row: LabelRow, _ range: NSRange) -> [Amount] {
    let text = row.text as NSString
    var part = text.substring(with: range)
    let heading = unitFirst.first(part)?[1]?.lowercased()
    if heading == nil { part = loneNine.replace(part, with: "$1 g") }
    let onlyValue = part.trimmingCharacters(in: .whitespaces)
    return amount.matches(part).compactMap { hit in
      guard hit[3] == nil, let digits = hit[1] else { return nil }
      var unit = hit[2]?.lowercased() ?? heading
      if ["mq", "rng", "m9"].contains(unit) { unit = "mg" }
      if unit == "q" { unit = "g" }
      var raw = digits
      if unit == nil, nutrient.unit == "g", raw.count >= 2, raw.hasSuffix("9") {
        raw.removeLast()  // "129" is "12g": every amount on a label has a unit
        unit = "g"
      } else if unit == nil, nutrient.unit == "g", raw == "9" {
        return nil  // a 9, or a g whose number is lost
      }
      guard let value = known(raw, hasUnit: unit != nil || raw == onlyValue, thousands: nutrient.unit == "mg") else { return nil }
      let converted: Double
      switch (nutrient.unit, unit) {
      case ("g", "g"), ("g", nil), ("mg", "mg"), ("mg", nil): converted = value
      case ("g", "mg"): converted = value / 1000
      case ("mg", "mcg"), ("mg", "µg"), ("mg", "μg"), ("mg", "ug"): converted = value / 1000
      case ("mg", "g"):
        guard value < 10 else { return nil }  // "160g" of sodium lost its m, but so may a digit have gone
        converted = value * 1000
      default: return nil
      }
      return Amount(value: (converted * 100).rounded() / 100, x: row.x(at: range.location + min(hit.range.location, range.length)), hadUnit: unit != nil)
    }
  }

  /// Calories, and kilojoules for a label that lists only those.
  private static func energy(in row: LabelRow, _ range: NSRange, needsUnit: Bool) -> (kcal: [Amount], kj: [Amount]) {
    let part = (row.text as NSString).substring(with: range)
    let onlyValue = part.trimmingCharacters(in: .whitespaces)
    var kcal: [Amount] = [], kj: [Amount] = [], plain: [Amount] = []
    for hit in amount.matches(part) where hit[3] == nil {
      let unit = hit[2]?.lowercased()
      guard let digits = hit[1], let value = known(digits, hasUnit: unit != nil || digits == onlyValue, thousands: true) else { continue }
      let found = Amount(value: value, x: row.x(at: range.location + hit.range.location))
      switch unit {
      case "kcal", "cal": kcal.append(found)
      case "kj": kj.append(found)
      case nil: plain.append(found)
      default: continue
      }
    }
    if needsUnit || !kcal.isEmpty || !kj.isEmpty { return (kcal, kj) }
    // The units are beside the name: "Energy (kJ/kcal) 1046/250", "Energy (kJ) 1046".
    switch (part.range(of: "kj", options: .caseInsensitive), part.range(of: "kcal", options: .caseInsensitive)) {
    case (.some(let j), .some(let c)):
      let first = plain.enumerated().filter { $0.offset % 2 == 0 }.map(\.element), second = plain.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
      return j.lowerBound < c.lowerBound ? (second, first) : (first, second)
    case (.some, nil): return ([], plain)
    default: return (plain, [])
    }
  }

  /// The calories are printed so large that they can end up on a row of their own.
  private static func loneNumber(near index: Int, in rows: [LabelRow]) -> Amount? {
    for i in [index + 1, index - 1] where rows.indices.contains(i) {
      let text = rows[i].text.trimmingCharacters(in: .whitespaces)
      if text.allSatisfy({ $0.isNumber || "Oo".contains($0) }), let value = known(text, hasUnit: false, thousands: true) {
        return Amount(value: value, x: rows[i].x(at: 0))
      }
    }
    return nil
  }

  /// A number whose digits may have been read as letters. Letters alone count only with a unit: "Og" is 0 g.
  static func known(_ raw: String, hasUnit: Bool, thousands: Bool) -> Double? {
    guard raw.contains(where: \.isNumber) || (hasUnit && (raw.count == 1 || raw.allSatisfy { "OoIl|".contains($0) })) else { return nil }
    let lookalikes: [Character: Character] = ["O": "0", "o": "0", "I": "1", "l": "1", "|": "1", "S": "5", "B": "8", ",": "."]
    let digits = String(raw.map { lookalikes[$0] ?? $0 })
    // "1,200 mg" and "1.046 kJ", but not "0.125"
    let parts = digits.split(separator: ".", omittingEmptySubsequences: false)
    if thousands, parts.count == 2, parts[1].count == 3, !parts[0].isEmpty, parts[0] != "0" { return Double(parts.joined()) }
    return Double(digits.hasPrefix(".") ? "0" + digits : digits)
  }

  private static func number(_ text: String) -> Double? { known(text, hasUnit: true, thousands: false) }
}
