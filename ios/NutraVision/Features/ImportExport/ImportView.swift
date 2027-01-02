import NutraCore
import SwiftUI
import UniformTypeIdentifiers

/// Brings in a diary from another app: pick its CSV file, check what was understood, add it. Use as a link's destination
/// or in a sheet's NavigationStack.
struct ImportView: View {
    @Environment(AppModel.self) private var app
    @State private var model = ImportModel()
    @State private var picking = false
    @State private var undoCandidate: ImportRecord?

    var body: some View {
        List {
            if let count = model.finished {
                finishedSection(count)
            } else if model.current != nil {
                sendingSection
            } else if let table = model.table {
                fileSection
                columnsSection(table)
                previewSections
            } else {
                introSection
            }
            if let error = model.error { Section { Text(error).font(.footnote).foregroundStyle(Theme.bad) } }
            if !model.records.isEmpty { recordsSection }
        }
        .navigationTitle("Import history")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(model.isSending)
        .interactiveDismissDisabled(model.isSending)
        .onAppear { model.loadRecords() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { picked in
            Task { await model.open(picked) }
        }
        .task(id: model.previewKey) { await model.makePreview() }
        .confirmationDialog("Undo this import?", isPresented: Binding { undoCandidate != nil } set: { if !$0 { undoCandidate = nil } },
                            titleVisibility: .visible, presenting: undoCandidate) { record in
            Button("Remove \(entries(record.rowIds.count))", role: .destructive) { Task { await model.undo(record, app: app) } }
        } message: { _ in
            Text("Everything this import added is removed, also entries you changed afterwards. The rest of your diary stays.")
        }
    }

    private func entries(_ count: Int) -> String { count == 1 ? "1 entry" : "\(count.formatted()) entries" }

    // MARK: Picking

    private var introSection: some View {
        Section {
            Button { picking = true } label: {
                HStack {
                    Label("Choose a CSV file", systemImage: "doc.badge.plus")
                    if model.isReading { Spacer(); ProgressView() }
                }
            }
            .disabled(model.isReading)
        } footer: {
            Text("""
            Export your data from your other app, for example MyFitnessPal, then choose the file here: food, weight or exercise, one \
            file at a time. If you got a ZIP file, tap it in the Files app first to open it.

            You'll see what is in the file before anything is added. Other body measurements aren't imported.
            """)
        }
    }

    private var fileSection: some View {
        Section {
            LabeledContent("File", value: model.fileName)
            Picker("What's in it", selection: Binding { model.reader?.kind ?? .food } set: { model.setKind($0) }) {
                ForEach(ImportKind.allCases) { Text($0.title).tag($0) }
            }
            Button("Choose another file") { picking = true }
        }
    }

    // MARK: Columns

    @ViewBuilder private func columnsSection(_ table: CSVTable) -> some View {
        if let reader = model.reader {
            Section {
                DisclosureGroup("Columns") {
                    ForEach(reader.kind.fields) { columnPicker($0, table) }
                }
                if reader.datesAreAmbiguous(in: table) {
                    Picker("Dates like 03/04", selection: Binding { reader.dateOrder } set: { model.reader?.dateOrder = $0 }) {
                        Text("Month first").tag(DateOrder.monthFirst)
                        Text("Day first").tag(DateOrder.dayFirst)
                    }
                }
                if reader.needsWeightUnit(in: table) {
                    Picker("Weights are in", selection: Binding { reader.weightUnit } set: { model.reader?.weightUnit = $0 }) {
                        ForEach(WeightUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                }
            } footer: {
                if !reader.missing.isEmpty {
                    Text("Choose the column for: \(reader.missing.map(\.title).joined(separator: ", ")).").foregroundStyle(Theme.bad)
                }
            }
        }
    }

    private func columnPicker(_ field: ImportField, _ table: CSVTable) -> some View {
        let selection = Binding<Int?> { model.reader?.columns[field] } set: { model.reader?.columns[field] = $0 }
        return Picker(field.title, selection: selection) {
            Text("Not in the file").tag(Int?.none)
            ForEach(Array(table.header.enumerated()), id: \.offset) { index, name in
                Text(name.isEmpty ? "Column \(index + 1)" : name).tag(Int?.some(index))
            }
        }
    }

    // MARK: Preview

    @ViewBuilder private var previewSections: some View {
        if let preview = model.preview {
            let count = preview.entries.ids.count
            Section {
                LabeledContent("New entries", value: count.formatted())
                if let first = preview.result.dates.min(), let last = preview.result.dates.max() {
                    LabeledContent("Dates", value: "\(first.formatted(date: .abbreviated, time: .omitted)) – \(last.formatted(date: .abbreviated, time: .omitted))")
                }
                if preview.duplicates > 0 { LabeledContent("Already in your diary", value: preview.duplicates.formatted()) }
                if model.reader?.kind == .food {
                    Toggle("Skip meals I already logged here", isOn: $model.skipsLoggedMeals)
                    if preview.mealsLogged > 0 { LabeledContent("Skipped for that", value: preview.mealsLogged.formatted()) }
                }
                ForEach(samples(preview.entries), id: \.id) { sample in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(sample.title)
                        Text(sample.date.formatted(date: .abbreviated, time: .omitted)).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("Check before adding")
            } footer: {
                Text("Check that these entries look right. Nutrients that the file doesn't list count as 0. Your care team sees imported entries like any others.")
            }
            if preview.result.skippedCount > 0 { skippedSection(preview.result) }
            Section {
                Button(count == 0 ? "Nothing new to add" : "Add \(entries(count))") { Task { await model.send(app: app) } }
                    .disabled(count == 0 || model.isSending)
            }
        } else if model.reader?.missing.isEmpty == true {
            Section {
                if model.error == nil {
                    HStack { Text("Reading the file"); Spacer(); ProgressView() }
                } else {
                    Button("Retry") { Task { await model.makePreview() } }
                }
            }
        }
    }

    private struct Sample { let id: UUID, title: String, date: Date }

    private func samples(_ entries: ImportModel.Entries) -> [Sample] {
        entries.foods.prefix(3).map { Sample(id: $0.id, title: "\($0.meal.title): \($0.syncTitle)", date: $0.loggedAt) }
            + entries.weights.prefix(3).map { Sample(id: $0.id, title: $0.syncTitle, date: $0.measuredAt) }
            + entries.workouts.prefix(3).map { Sample(id: $0.id, title: $0.syncTitle, date: $0.startedAt) }
    }

    private func skippedSection(_ result: ImportReader.Result) -> some View {
        Section("Rows left out") {
            ForEach(result.skipped.sorted { $0.value.count > $1.value.count }, id: \.key) { reason, lines in
                VStack(alignment: .leading, spacing: 2) {
                    LabeledContent(reason, value: lines.count.formatted())
                    Text("Line \(lines.prefix(5).map { "\($0)" }.joined(separator: ", "))\(lines.count > 5 ? " and more" : "")")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Sending

    private var sendingSection: some View {
        Section {
            let total = model.current?.entries.ids.count ?? 0
            ProgressView(value: Double(model.sent), total: Double(max(total, 1))) {
                Text("\(model.sent.formatted()) of \(entries(total)) added")
            }
            if !model.isSending {
                Button("Continue") { Task { await model.send(app: app) } }
                if let record = model.current?.record {
                    Button("Undo this import", role: .destructive) { undoCandidate = record }
                }
            }
        } footer: {
            Text(model.isSending ? "Keep the app open until this is done." : "Continuing doesn't add anything twice.")
        }
    }

    private func finishedSection(_ count: Int) -> some View {
        Section {
            Label("Added \(entries(count))", systemImage: "checkmark.circle.fill").foregroundStyle(Theme.accent2)
            Button("Import another file") { model.reset() }
        } footer: {
            Text("Your profile weight and targets haven't changed, and nothing was sent to Apple Health.")
        }
    }

    private var recordsSection: some View {
        Section {
            ForEach(model.records) { record in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(record.fileName)
                        Text("\(record.date.formatted(date: .abbreviated, time: .shortened)) · \(entries(record.rowIds.count))\(record.isFinished ? "" : ", not finished")")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if model.undoing == record.id {
                        ProgressView()
                    } else {
                        Button("Undo") { undoCandidate = record }
                            .buttonStyle(.bordered).controlSize(.small)
                            .accessibilityLabel("Undo import of \(record.fileName)")
                            .disabled(model.undoing != nil || model.isSending)
                    }
                }
            }
        } header: {
            Text("Past imports")
        } footer: {
            Text("The last 20 can be undone on this iPhone until you sign out.")
        }
    }
}
