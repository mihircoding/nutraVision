import Foundation
import NutraCore
import Observation

/// One import, kept on this iPhone so that it can be undone. Saved before anything is sent: an import that stops halfway
/// can be undone too.
struct ImportRecord: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    var fileName: String
    var table: SyncTable
    var rowIds: [UUID]
    var isFinished = false
}

extension ImportKind {
    var table: SyncTable {
        switch self {
        case .food: return .food
        case .weight: return .weights
        case .exercise: return .workouts
        }
    }
}

extension Backend {
    /// Stores imported rows. Safe to repeat: a row that is already there is left as it is.
    func importRows<Row: DiaryRow>(_ rows: [Row]) async throws {
        let batch = rows.map { $0.forServer(minerals: hasMinerals) }
        try await run {
            try await client.from(Row.syncTable.rawValue)
                .upsert(batch, onConflict: "id", returning: .minimal, ignoreDuplicates: true).execute()
        }
    }

    func deleteRows(_ table: SyncTable, ids: [UUID]) async throws {
        try await run { try await client.from(table.rawValue).delete().in("id", values: ids).execute() }
    }
}

/// Reads a file from another app, shows what is in it, and adds it to the diary. Unlike a normal entry an import isn't
/// queued: thousands of rows would block everything logged after them, so it needs a connection.
@Observable
@MainActor
final class ImportModel {
    /// The entries of one import, with their ids: trying again sends the same ones.
    struct Entries {
        var foods: [FoodLogRow] = []
        var weights: [WeightLogRow] = []
        var workouts: [WorkoutRow] = []
        var ids: [UUID] { foods.map(\.id) + weights.map(\.id) + workouts.map(\.id) }
    }

    struct Preview {
        var result: ImportReader.Result
        var entries: Entries
        /// Already in the diary.
        var duplicates: Int
        /// Foods left out because something was logged for that meal.
        var mealsLogged: Int
    }

    private(set) var fileName = ""
    private(set) var table: CSVTable?
    var reader: ImportReader?
    var skipsLoggedMeals = true
    private(set) var preview: Preview?
    private(set) var isReading = false
    private(set) var error: String?

    /// The import that is being sent, or stopped halfway.
    private(set) var current: (record: ImportRecord, entries: Entries)?
    private(set) var isSending = false
    private(set) var sent = 0
    private(set) var finished: Int?

    private(set) var records: [ImportRecord] = []
    private(set) var undoing: UUID?

    func loadRecords() { records = DiarySync.shared.imports.reversed() }

    // MARK: The file

    func open(_ picked: Result<URL, Error>) async {
        reset()
        let url: URL
        switch picked {
        case .success(let file): url = file
        case .failure(let failure):
            error = failure.localizedDescription
            return
        }
        isReading = true
        defer { isReading = false }
        do {
            let found = try await Task.detached(priority: .userInitiated) { try Self.read(url) }.value
            fileName = url.lastPathComponent
            table = found
            reader = ImportReader(guessing: found, weightUnit: .current)
        } catch {
            self.error = error.localizedDescription
        }
    }

    nonisolated private static func read(_ url: URL) throws -> CSVTable {
        let allowed = url.startAccessingSecurityScopedResource()
        defer { if allowed { url.stopAccessingSecurityScopedResource() } }
        // Before loading it, or a huge file could end the app.
        if let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > CSVTable.maxBytes { throw CSVTable.Problem.tooLarge }
        return try CSVTable(Data(contentsOf: url))
    }

    func reset() {
        table = nil
        reader = nil
        preview = nil
        error = nil
        current = nil
        finished = nil
        sent = 0
    }

    /// Changes whenever the preview has to be worked out again.
    var previewKey: String {
        guard let reader else { return "" }
        let columns = reader.columns.map { "\($0.key.rawValue)=\($0.value)" }.sorted().joined(separator: ",")
        return "\(fileName)|\(reader.kind)|\(columns)|\(reader.dateOrder)|\(reader.weightUnit)|\(skipsLoggedMeals)"
    }

    func setKind(_ kind: ImportKind) {
        guard let table, reader?.kind != kind else { return }
        reader?.kind = kind
        reader?.columns = ImportField.guess(header: table.header).filter { kind.fields.contains($0.key) }
    }

    // MARK: Preview

    func makePreview() async {
        preview = nil
        error = nil
        guard let table, let reader, reader.missing.isEmpty, let userId = Backend.shared.userId, current == nil else { return }
        do {
            let result = await Task.detached(priority: .userInitiated) { reader.read(table) }.value
            try Task.checkCancellation()
            guard let first = result.dates.min(), let last = result.dates.max() else {
                preview = Preview(result: result, entries: Entries(), duplicates: 0, mealsLogged: 0)
                return
            }
            // Whole days, to find what was logged at another time of the same day.
            let from = Backend.dayInterval(first).start, to = Backend.dayInterval(last).end
            let found: Preview
            switch reader.kind {
            case .food:
                found = foods(result, userId, try await Backend.shared.foodLogs(userId: userId, from: from, to: to))
            case .weight:
                found = weights(result, userId, try await Backend.shared.weights(userId: userId, from: from, to: to))
            case .exercise:
                found = workouts(result, userId, try await Backend.shared.workouts(userId: userId, from: from, to: to))
            }
            try Task.checkCancellation()
            preview = found
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func foods(_ result: ImportReader.Result, _ userId: UUID, _ existing: [FoodLogRow]) -> Preview {
        let keys = existing.map { ImportDuplicates.foodKey(at: $0.loggedAt, meal: $0.meal, name: $0.name, kcal: $0.total.kcal) }
        let new = ImportDuplicates.new(result.foods, existing: keys) {
            ImportDuplicates.foodKey(at: $0.at, meal: $0.meal, name: $0.name, kcal: $0.nutrients.kcal)
        }
        func slot(_ date: Date, _ meal: Meal) -> String { "\(DayKey.key(for: date))|\(meal.rawValue)" }
        let logged = Set(existing.map { slot($0.loggedAt, $0.meal) })
        let wanted = skipsLoggedMeals ? new.filter { !logged.contains(slot($0.at, $0.meal)) } : new
        let rows = wanted.map {
            FoodLogRow(userId: userId, loggedAt: $0.at, meal: $0.meal, name: $0.name, brand: $0.brand, servingDesc: $0.serving,
                       servings: 1, perServing: $0.nutrients, source: .manual)
        }
        return Preview(result: result, entries: Entries(foods: rows), duplicates: result.foods.count - new.count,
                       mealsLogged: new.count - wanted.count)
    }

    private func weights(_ result: ImportReader.Result, _ userId: UUID, _ existing: [WeightLogRow]) -> Preview {
        let new = ImportDuplicates.new(result.weights, existing: existing.map { ImportDuplicates.weightKey(at: $0.measuredAt, kg: $0.weightKg) }) {
            ImportDuplicates.weightKey(at: $0.at, kg: $0.kg)
        }
        let rows = new.map { WeightLogRow(userId: userId, measuredAt: $0.at, weightKg: $0.kg, source: .manual) }
        return Preview(result: result, entries: Entries(weights: rows), duplicates: result.weights.count - new.count, mealsLogged: 0)
    }

    private func workouts(_ result: ImportReader.Result, _ userId: UUID, _ existing: [WorkoutRow]) -> Preview {
        let keys = existing.map { ImportDuplicates.workoutKey(at: $0.startedAt, kind: $0.kind, minutes: $0.durationMin) }
        let new = ImportDuplicates.new(result.workouts, existing: keys) {
            ImportDuplicates.workoutKey(at: $0.at, kind: $0.kind, minutes: $0.minutes)
        }
        let rows = new.map {
            WorkoutRow(userId: userId, startedAt: $0.at, kind: $0.kind, durationMin: $0.minutes, kcal: $0.kcal,
                       distanceKm: $0.distanceKm, notes: $0.notes, source: .manual)
        }
        return Preview(result: result, entries: Entries(workouts: rows), duplicates: result.workouts.count - new.count, mealsLogged: 0)
    }

    // MARK: Sending

    /// Starts the previewed import, or goes on with the one that stopped.
    func send(app: AppModel) async {
        guard !isSending else { return }
        isSending = true
        error = nil
        defer { isSending = false }
        do {
            if current == nil {
                guard let preview, let reader, !preview.entries.ids.isEmpty else { return }
                let record = ImportRecord(fileName: fileName, table: reader.kind.table, rowIds: preview.entries.ids)
                try DiarySync.shared.saveImports(DiarySync.shared.imports + [record])
                current = (record, preview.entries)
            }
            guard let (record, entries) = current else { return }
            sent = 0
            try await send(entries.foods)
            try await send(entries.weights)
            try await send(entries.workouts)
            finished = entries.ids.count
            current = nil
            var all = DiarySync.shared.imports
            if let i = all.firstIndex(where: { $0.id == record.id }) { all[i].isFinished = true }
            try? DiarySync.shared.saveImports(all)
        } catch {
            self.error = error.localizedDescription
        }
        loadRecords()
        await showChanges(app)
    }

    private func send<Row: DiaryRow>(_ rows: [Row]) async throws {
        for start in stride(from: 0, to: rows.count, by: 500) {
            let batch = Array(rows[start..<min(start + 500, rows.count)])
            try await Backend.shared.importRows(batch)
            sent += batch.count
        }
    }

    /// Removes everything an import added, also what was changed since.
    func undo(_ record: ImportRecord, app: AppModel) async {
        guard undoing == nil, !isSending else { return }
        undoing = record.id
        error = nil
        defer { undoing = nil }
        do {
            for start in stride(from: 0, to: record.rowIds.count, by: 100) {  // the ids go in the URL
                try await Backend.shared.deleteRows(record.table, ids: Array(record.rowIds[start..<min(start + 100, record.rowIds.count)]))
            }
            try DiarySync.shared.saveImports(DiarySync.shared.imports.filter { $0.id != record.id })
            reset()
        } catch {
            self.error = error.localizedDescription
        }
        loadRecords()
        await showChanges(app)
    }

    private func showChanges(_ app: AppModel) async {
        await DiarySync.shared.refreshCopy(force: true)
        app.weightsVersion += 1
        try? await app.reloadToday()
    }
}
