import Charts
import NutraCore
import SwiftUI

/// Waist, hip, chest, arm, thigh, neck and body fat over the last year. Numbers only: nothing here says what a body
/// should be. Doctors see the same, read-only.
struct MeasurementsView: View {
    let userId: UUID
    let subject: ProfileRow?

    @Environment(AppModel.self) private var app
    @AppStorage(LengthUnit.storageKey) private var unit = LengthUnit.localDefault
    /// Oldest first.
    @State private var rows: [BodyMeasurementRow] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var chosen: MeasurementKind?
    @State private var logging = false
    @State private var showsPhotos = false

    private var readOnly: Bool { subject != nil }
    private var kinds: [MeasurementKind] { MeasurementKind.allCases.filter { kind in rows.contains { $0.kind == kind } } }
    private var kind: MeasurementKind { chosen.flatMap { kinds.contains($0) ? $0 : nil } ?? kinds.first ?? .waist }

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            if !loaded && error == nil {
                EmptyNote("", loaded: false, failed: false)
            } else if loaded && rows.isEmpty {
                empty
            } else if loaded {
                latest
                trend
            }
            if showsPhotos {
                Section {
                    NavigationLink("Progress photos") { ProgressPhotosView(userId: userId) }
                } footer: {
                    Text("Kept only on this iPhone.")
                }
            }
            if !readOnly {
                Section {} footer: { Text("Doctors you accepted can see your measurements. They can't see photos.") }
            }
        }
        .toolTitle("Measurements", subject: subject)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if !readOnly {
                    Button { logging = true } label: { Image(systemName: "plus") }.accessibilityLabel("Log measurements")
                }
            }
        }
        .sheet(isPresented: $logging) { LogMeasurementsView(userId: userId) { await load() } }
        .task { await load() }
        .refreshable { await load() }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("No measurements yet", systemImage: "ruler")
        } description: {
            if !readOnly { Text("Log any you like: waist, hip, chest, arm, thigh, neck or body fat.") }
        } actions: {
            if !readOnly { Button("Log measurements") { logging = true }.buttonStyle(.borderedProminent) }
        }
    }

    private var latest: some View {
        Section("Latest") {
            ForEach(kinds) { kind in
                if let row = rows.last(where: { $0.kind == kind }) {
                    LabeledContent {
                        Text(kind.format(row.value, unit)).monospacedDigit()
                    } label: {
                        Text(kind.title)
                        Text(row.measuredAt, format: .dateTime.day().month().year())
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Picker("Unit", selection: $unit) {
                ForEach(LengthUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
        }
    }

    private var trend: some View {
        let shown = rows.filter { $0.kind == kind }
        return Section {
            Picker("Measurement", selection: Binding(get: { kind }, set: { chosen = $0 })) {
                ForEach(kinds) { Text($0.title).tag($0) }
            }
            if shown.count > 1 { MeasurementChart(kind: kind, rows: shown, unit: unit) }
            ForEach(shown.reversed()) { row in
                HStack {
                    Text(row.measuredAt, format: .dateTime.day().month().year())
                    Spacer()
                    Text(kind.format(row.value, unit)).monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .swipeActions {
                    if !readOnly {
                        Button(role: .destructive) { Task { await delete(row) } } label: { Label("Delete", systemImage: "trash") }
                    }
                }
            }
        } header: {
            Text("Last 12 months")
        }
    }

    private func load() async {
        // Before the network: photos are on this iPhone and can always be reached.
        if !readOnly, ProgressPhotoStore.hasPhotos(userId: userId) { showsPhotos = true }
        let now = Date()
        do {
            let fresh = try await Backend.shared.measurements(userId: userId, from: now.addingTimeInterval(-366 * 86_400),
                                                              to: now.addingTimeInterval(86_400))
            try await Backend.shared.requireAccess(to: userId)
            rows = fresh
            loaded = true
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        // Only pointed out to people for whom nothing speaks against it; not when that can't be checked.
        if !readOnly, !showsPhotos, let profile = app.profile, profile.offers(.progressPhotos) {
            do { showsPhotos = try await app.block(for: .progressPhotos) == nil } catch {}
        }
    }

    private func delete(_ row: BodyMeasurementRow) async {
        do {
            try await Backend.shared.deleteMeasurement(id: row.id)
            rows.removeAll { $0.id == row.id }
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct MeasurementChart: View {
    let kind: MeasurementKind
    /// Oldest first, at least two.
    let rows: [BodyMeasurementRow]
    let unit: LengthUnit

    private var domain: ClosedRange<Double> {
        let values = rows.map(\.value)
        return kind.shown((values.min() ?? 0) - 2, unit)...kind.shown((values.max() ?? 0) + 2, unit)
    }

    var body: some View {
        Chart(rows) { row in
            LineMark(x: .value("Date", row.measuredAt), y: .value(kind.title, kind.shown(row.value, unit)))
                .foregroundStyle(Theme.accent2)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            PointMark(x: .value("Date", row.measuredAt), y: .value(kind.title, kind.shown(row.value, unit)))
                .foregroundStyle(Theme.accent2)
        }
        .chartYScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .frame(height: 180)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.title) over time")
        .accessibilityValue(spoken)
    }

    private var spoken: String {
        guard let first = rows.first, let last = rows.last else { return "" }
        return "\(counted(rows.count, "measurement")), from \(kind.format(first.value, unit)) to \(kind.format(last.value, unit))"
    }
}
