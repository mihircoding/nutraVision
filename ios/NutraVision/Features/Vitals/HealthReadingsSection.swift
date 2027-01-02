import NutraCore
import SwiftUI

/// Blood pressure and blood sugar with Apple Health: what comes in and what goes out, each off until it's turned on.
struct HealthReadingsSection: View {
    static let sensorNote = "A glucose sensor writes hundreds of readings a day. NutraVision keeps the last one of each hour, plus the lowest when it's low and the highest when it's very high."

    @Environment(AppModel.self) private var app
    @State private var busy = false
    @State private var message: String?
    @State private var error: String?

    private var readings: HealthReadings { .shared }

    var body: some View {
        Section {
            Toggle("Import readings", isOn: Binding { readings.importsReadings } set: { on in
                run {
                    try await readings.setImporting(on)
                    if on { try await sync() }
                }
            })
            .tint(Theme.accent)
            .disabled(busy)
            if readings.importsReadings {
                Button("Sync readings now") { run { try await sync() } }.disabled(busy || readings.isImporting)
            }
            Toggle("Save the readings I log", isOn: Binding { readings.savesReadings } set: { on in
                run { try await readings.setSaving(on) }
            })
            .tint(Theme.accent)
            .disabled(busy)
            if readings.isImporting {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(readings.added == 0 ? "Looking for readings…" : "\(readings.added.formatted()) added so far…")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
        } header: {
            Text("Blood pressure and blood sugar")
        } footer: {
            Text("Imports what your blood pressure cuff or glucose meter saved in Apple Health in the last year, with your pulse. Doctors you accept can see these readings and which app or device they came from. New readings come in when you open NutraVision, so don't rely on it for alarms.\n\n\(Self.sensorNote)\n\nTurning an import off keeps what came in. Saving applies to readings you log from then on.")
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        error = nil
        message = nil
        Task {
            defer { busy = false }
            do { try await work() } catch {
                if !(error is CancellationError) { self.error = error.localizedDescription }
            }
        }
    }

    private func sync() async throws {
        guard !readings.isImporting else { return }
        guard !DiarySync.shared.hasNoNetwork else {
            message = "There's no connection. Readings come in the next time you open NutraVision with one."
            return
        }
        try await app.importReadings()
        switch readings.added {
        case 0: message = "Nothing new. If you expected readings, check below that NutraVision may read them."
        case 1: message = "1 reading added."
        default: message = "\(readings.added.formatted()) readings added."
        }
    }
}
