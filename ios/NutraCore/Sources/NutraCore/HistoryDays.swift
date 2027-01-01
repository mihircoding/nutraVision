import Foundation

/// The entries of one local day, newest first.
public struct HistoryDay<Item>: Identifiable {
    public let day: Date
    public let items: [Item]
    public var id: Date { day }

    /// Newest day first.
    public static func group(_ items: [Item], calendar: Calendar = .current, at date: (Item) -> Date) -> [HistoryDay] {
        Dictionary(grouping: items) { calendar.startOfDay(for: date($0)) }
            .map { HistoryDay(day: $0.key, items: $0.value.sorted { date($0) > date($1) }) }
            .sorted { $0.day > $1.day }
    }
}

extension HistoryDay: Equatable where Item: Equatable {}
extension HistoryDay: Sendable where Item: Sendable {}

extension DayWindow {
    /// A page of history: the day of the newest entry and the ones before it. Starting at an entry skips empty months.
    public static func page(endingOn newest: Date, days: Int, calendar: Calendar = .current) -> DayWindow {
        let day = calendar.startOfDay(for: newest)
        let end = calendar.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86_400)
        return DayWindow(start: calendar.date(byAdding: .day, value: -days, to: end) ?? day, end: end, calendar: calendar)
    }
}
