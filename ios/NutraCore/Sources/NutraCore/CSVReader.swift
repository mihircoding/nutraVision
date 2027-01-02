import Foundation

/// A CSV file someone picked: whatever encoding, separator and line endings their other app or spreadsheet wrote.
public struct CSVTable: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        /// Where it starts in the file, counting from 1.
        public let line: Int
        public let cells: [String]
    }

    public enum Problem: LocalizedError, Equatable {
        case notText, empty, tooLarge, tooManyRows

        public var errorDescription: String? {
            switch self {
            case .notText: return "This doesn't look like a CSV file. If you got a ZIP file, open it in the Files app first and pick one of the CSV files inside."
            case .empty: return "This file has no rows to import."
            case .tooLarge: return "This file is larger than 10 MB. Split it into smaller files, for example one per year."
            case .tooManyRows: return "This file has more than 20,000 rows. Split it into smaller files, for example one per year."
            }
        }
    }

    public static let maxBytes = 10 * 1_024 * 1_024
    public static let maxRows = 20_000
    private static let maxColumns = 200

    public let header: [String]
    public let rows: [Row]
    /// Numbers are written "12,5", so a dot can only separate thousands.
    public let decimalComma: Bool

    public init(_ data: Data) throws {
        guard data.count <= Self.maxBytes else { throw Problem.tooLarge }
        guard let text = Self.text(data) else { throw Problem.notText }
        let separator = Self.separator(in: text)
        var all = try Self.parse(text, separator: separator)
        // Some exports start with a title or an empty line: the header is the first line that names a date column.
        let named = all.prefix(10).firstIndex { ImportField.guess(header: $0.cells).keys.contains(.date) && $0.cells.count > 1 }
        guard let start = named ?? all.indices.first else { throw Problem.empty }
        header = all[start].cells
        all.removeFirst(start + 1)
        guard !all.isEmpty else { throw Problem.empty }
        rows = all
        decimalComma = separator != UInt8(ascii: ",") && all.contains { row in row.cells.contains(where: Self.hasDecimalComma) }
    }

    public func cell(_ column: Int?, in row: Row) -> String {
        guard let column, row.cells.indices.contains(column) else { return "" }
        let value = row.cells[column].trimmingCharacters(in: .whitespacesAndNewlines)
        // Our own export puts an apostrophe before text that a spreadsheet would run as a formula.
        if value.hasPrefix("'"), let next = value.dropFirst().first, "=+-@".contains(next) { return String(value.dropFirst()) }
        return value
    }

    private static func hasDecimalComma(_ cell: String) -> Bool {
        let parts = cell.split(separator: ",", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[1].isEmpty && parts[1].count != 3
            && parts[1].allSatisfy(\.isNumber) && parts[0].allSatisfy { $0.isNumber || $0 == "." || $0 == "-" } && !parts[0].isEmpty
    }

    private static func text(_ data: Data) -> String? {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) { return String(data: data.dropFirst(3), encoding: .utf8) }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        guard !data.contains(0) else { return nil }  // a ZIP or a spreadsheet, not text
        return String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252)
    }

    /// The separator that splits the first lines into the most columns.
    private static func separator(in text: String) -> UInt8 {
        let start = text.split(whereSeparator: \.isNewline).prefix(5)
        let candidates = [",", ";", "\t"].map { c in (c, start.map { $0.filter { String($0) == c }.count }.max() ?? 0) }
        let best = candidates.reduce(candidates[0]) { $1.1 > $0.1 ? $1 : $0 }
        return best.0.utf8.first ?? UInt8(ascii: ",")
    }

    /// RFC 4180, forgiving about line endings and a quote inside an unquoted cell. Empty lines are left out.
    static func parse(_ text: String, separator: UInt8 = UInt8(ascii: ",")) throws -> [Row] {
        let quote = UInt8(ascii: "\""), cr = UInt8(ascii: "\r"), lf = UInt8(ascii: "\n")
        let bytes = Array(text.utf8)
        var rows: [Row] = []
        var cells: [String] = []
        var cell: [UInt8] = []
        var quoted = false
        var line = 1, rowLine = 1
        var i = 0

        func endCell() {
            if cells.count < maxColumns { cells.append(String(decoding: cell, as: UTF8.self)) }
            cell.removeAll(keepingCapacity: true)
        }
        func endRow() throws {
            endCell()
            if cells.contains(where: { !$0.allSatisfy(\.isWhitespace) }) { rows.append(Row(line: rowLine, cells: cells)) }
            if rows.count > maxRows + 1 { throw Problem.tooManyRows }
            cells = []
        }
        while i < bytes.count {
            let byte = bytes[i]
            if byte == lf || (byte == cr && (i + 1 == bytes.count || bytes[i + 1] != lf)) { line += 1 }
            if quoted {
                if byte != quote {
                    cell.append(byte)
                } else if i + 1 < bytes.count, bytes[i + 1] == quote {
                    cell.append(quote)
                    i += 1
                } else {
                    quoted = false
                }
            } else if byte == quote, cell.isEmpty {
                quoted = true
            } else if byte == separator {
                endCell()
            } else if byte == cr || byte == lf {
                if byte == cr, i + 1 < bytes.count, bytes[i + 1] == lf {
                    i += 1
                    line += 1
                }
                try endRow()
                rowLine = line
            } else {
                cell.append(byte)
            }
            i += 1
        }
        if !cell.isEmpty || !cells.isEmpty { try endRow() }
        return rows
    }
}
