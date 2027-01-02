import Foundation

/// The order of day and month in dates like 03/04/2026.
public enum DateOrder: String, CaseIterable, Sendable {
    case monthFirst, dayFirst

    public static var localDefault: DateOrder {
        let format = DateFormatter.dateFormat(fromTemplate: "dM", options: 0, locale: .current) ?? "dM"
        guard let d = format.firstIndex(of: "d"), let m = format.firstIndex(where: { $0 == "M" || $0 == "L" }) else { return .dayFirst }
        return m < d ? .monthFirst : .dayFirst
    }

    /// What the dates themselves show, as 25/12 can only be a day first. Nil when any of them could be either.
    public static func detect(_ dates: [String]) -> DateOrder? {
        for date in dates {
            guard let parts = ImportDate.numbers(date), parts[0] < 1_000 else { continue }
            if parts[0] > 12 { return .dayFirst }
            if parts[1] > 12 { return .monthFirst }
        }
        return nil
    }

    /// Whether the order matters for any of these.
    public static func isNeeded(_ dates: [String]) -> Bool {
        dates.contains { ImportDate.numbers($0).map { $0[0] < 1_000 } ?? false }
    }
}

enum ImportDate {
    /// The three numbers of "2026-01-31", "31.1.26" or "1/31/2026", before any time.
    static func numbers(_ text: String) -> [Int]? {
        let day = text.prefix { !$0.isWhitespace && $0 != "T" && $0 != "," }
        let parts = day.split(whereSeparator: { "-/.".contains($0) }).map { Int($0) }
        guard parts.count == 3, let a = parts[0], let b = parts[1], let c = parts[2], a > 0, b > 0, c > 0 else { return nil }
        return [a, b, c]
    }

    /// A date, with its time when there is one. Nil when it isn't a real date.
    static func parse(_ text: String, time: String, order: DateOrder, calendar: Calendar) -> (date: Date, hasTime: Bool)? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.contains("T"), let moment = iso(text) { return (moment, true) }  // has its own time zone
        guard let (year, month, day) = numbers(text).map({ ymd($0, order) }) ?? named(text) else { return nil }
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let clock = clock(time) ?? clock(afterDate(text))
        var parts = DateComponents(year: year, month: month, day: day, hour: clock?.hour ?? 12, minute: clock?.minute ?? 0)
        parts.calendar = gregorian
        // Not 31 February, which the calendar would turn into 3 March.
        guard DateComponents(calendar: gregorian, year: year, month: month, day: day).isValidDate,
              let date = gregorian.date(from: parts) else { return nil }
        return (date, clock != nil)
    }

    private static func ymd(_ n: [Int], _ order: DateOrder) -> (Int, Int, Int) {
        if n[0] >= 1_000 { return (n[0], n[1], n[2]) }
        let year = n[2] < 100 ? 2_000 + n[2] : n[2]
        return order == .dayFirst ? (year, n[1], n[0]) : (year, n[0], n[1])
    }

    private static func iso(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }

    /// "Jan 31, 2026" or "31 January 2026", in English.
    private static func named(_ text: String) -> (Int, Int, Int)? {
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        let words = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        guard let month = words.lazy.compactMap({ w in w.count >= 3 ? months.firstIndex(of: String(w.prefix(3))) : nil }).first else { return nil }
        let numbers = words.compactMap { Int($0) }
        guard let day = numbers.first, numbers.count > 1, numbers[1] >= 1_000 else { return nil }
        return (numbers[1], month + 1, day)
    }

    private static func afterDate(_ text: String) -> String {
        guard let colon = text.firstIndex(of: ":") else { return "" }
        var start = colon
        while start > text.startIndex, text[text.index(before: start)].isNumber { start = text.index(before: start) }
        return String(text[start...])
    }

    /// "8:05", "08:05:30", "8:05 PM".
    private static func clock(_ text: String) -> (hour: Int, minute: Int)? {
        let lower = text.lowercased().trimmingCharacters(in: .whitespaces)
        let parts = lower.split(separator: ":")
        guard parts.count >= 2, var hour = Int(parts[0]), let minute = Int(parts[1].prefix(2)), (0..<60).contains(minute) else { return nil }
        let letters = lower.filter(\.isLetter)
        if letters.hasPrefix("p"), hour < 12 { hour += 12 }
        if letters.hasPrefix("a"), hour == 12 { hour = 0 }
        return (0..<24).contains(hour) ? (hour, minute) : nil
    }
}
