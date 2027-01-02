import NutraCore
import SwiftUI

/// The patient's blood pressure and blood sugar over the last 90 days: charts, then every reading.
/// Doctors they share with see the same readings.
struct VitalsView: View {
    @Environment(AppModel.self) private var app
    @AppStorage(GlucoseUnit.storageKey) private var unit = GlucoseUnit.localDefault
    /// Oldest first.
    @State private var vitals: [VitalLogRow] = []
    @State private var loaded = false
    @State private var error: String?
    @State private var logging: VitalKind?
    @State private var exported: ExportFile?
    @State private var exporting = false
    @State private var exportTask: Task<Void, Never>?

    private var bloodPressure: [VitalLogRow] { vitals.filter { $0.kind == .bloodPressure } }
    private var glucose: [VitalLogRow] { vitals.filter { $0.kind == .glucose } }

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            if let pregnant = app.profile?.isPregnant,
               [bloodPressure.last, glucose.last].contains(where: { $0?.needsAdvice(pregnant: pregnant) ?? false }) {
                Section { FreshReadingAdvice(bloodPressure: bloodPressure.last, glucose: glucose.last, pregnant: pregnant) }
            }
            UnsentNote(table: .vitals)
            if loaded && vitals.isEmpty && error == nil {
                ContentUnavailableView {
                    Label("No readings yet", systemImage: "heart.text.square")
                } description: {
                    Text("Log your blood pressure or blood sugar to see your trends, and to share them with your care team.")
                } actions: {
                    Button("Log blood pressure") { logging = .bloodPressure }.buttonStyle(.borderedProminent)
                    Button("Log blood sugar") { logging = .glucose }.buttonStyle(.bordered)
                }
            }
            if !bloodPressure.isEmpty {
                Section {
                    BloodPressureSummary(readings: bloodPressure)
                    BloodPressureChart(readings: bloodPressure)
                    ForEach(bloodPressure.reversed()) { row($0) }
                } header: {
                    Text("Blood pressure")
                } footer: {
                    Text("Dashed lines: 130/80, the goal for most adults on treatment. Your doctor may set a different one.")
                }
            }
            if !glucose.isEmpty {
                Section {
                    GlucoseSummary(readings: glucose, unit: unit)
                    GlucoseChart(readings: glucose, unit: unit, pregnant: app.profile?.isPregnant ?? false)
                    ForEach(glucose.reversed()) { row($0) }
                } header: {
                    Text("Blood sugar")
                } footer: {
                    Text("Dashed lines: \(unit.format(70)) and \(unit.format(180)). Targets for most adults with diabetes are \(unit.format(80))–\(unit.format(130)) before meals and under \(unit.format(180)) after.")
                }
            }
            if HealthSync.isAvailable {
                Section {
                    NavigationLink { AppleHealthView() } label: {
                        Label(HealthReadings.shared.importsReadings ? "Apple Health" : "Import readings from Apple Health", systemImage: "heart")
                    }
                } footer: {
                    if glucose.contains(where: { $0.source == .healthkit }) { Text(HealthReadingsSection.sensorNote) }
                }
            }
            if !vitals.isEmpty {
                Section("Sources") {
                    if !bloodPressure.isEmpty { ForEach(AdviceSources.bloodPressure, id: \.self) { SourceLink(source: $0) } }
                    if !glucose.isEmpty { ForEach(AdviceSources.glucose, id: \.self) { SourceLink(source: $0) } }
                }
                Section {
                    Text("NutraVision is not medical advice. Follow the plan your doctor gave you.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Vitals")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Blood pressure", systemImage: "heart") { logging = .bloodPressure }
                    Button("Blood sugar", systemImage: "drop") { logging = .glucose }
                    Picker("Blood sugar unit", selection: $unit) {
                        ForEach(GlucoseUnit.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Log a reading")
            }
            ToolbarItem(placement: .secondaryAction) {
                Button {
                    exportTask = Task { await export() }
                } label: {
                    Label("Export \(DiaryExport.days) days (CSV)", systemImage: "square.and.arrow.up")
                }
                .disabled(exporting)
            }
        }
        .onDisappear { exportTask?.cancel() }  // no sheet would open to clean its file up
        .sheet(item: $exported, onDismiss: { DiaryExport.removeFiles() }) { ShareSheet(url: $0.url) }
        .sheet(item: $logging) { kind in LogVitalView(kind: kind) }
        .task(id: app.vitalsVersion) { await load() }
        .refreshable {
            try? await app.importReadings()
            await load()
        }
    }

    private func row(_ vital: VitalLogRow) -> some View {
        VitalRowView(vital: vital, unit: unit, pregnant: app.profile?.isPregnant ?? false)
            .swipeActions {
                Button(role: .destructive) { Task { await delete(vital) } } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
    }

    private func load() async {
        guard let userId = Backend.shared.userId else { return }
        let now = Date()
        do {
            vitals = try await Backend.shared.savedVitals(userId: userId, from: now.addingTimeInterval(-90 * 86_400),
                                                          to: now.addingTimeInterval(86_400))
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        loaded = true
    }

    /// Readings, symptoms and drinks, for a doctor who doesn't use NutraVision.
    private func export() async {
        guard let profile = app.profile else { return }
        exporting = true
        defer { exporting = false }
        do {
            exported = ExportFile(url: try await DiaryExport.readingsFile(for: profile))
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
    }

    private func delete(_ vital: VitalLogRow) async {
        do {
            try await Backend.shared.removeVital(vital)
            vitals.removeAll { $0.id == vital.id }
            app.vitalsVersion += 1
        } catch {
            self.error = error.localizedDescription
        }
    }
}
