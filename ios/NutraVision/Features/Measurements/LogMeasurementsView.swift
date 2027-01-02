import NutraCore
import SwiftUI

/// Any of the measurements, for one day. What is left empty isn't saved.
struct LogMeasurementsView: View {
    let userId: UUID
    let onSaved: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(LengthUnit.storageKey) private var unit = LengthUnit.localDefault
    @State private var date = Date()
    @State private var texts: [MeasurementKind: String] = [:]
    @State private var saving = false
    @State private var error: String?

    private func text(_ kind: MeasurementKind) -> String { (texts[kind] ?? "").trimmingCharacters(in: .whitespaces) }
    private var typed: [MeasurementKind] { MeasurementKind.allCases.filter { !text($0).isEmpty } }
    private var wrong: [MeasurementKind] { typed.filter { $0.parse(text($0), unit) == nil } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    Picker("Unit", selection: $unit) {
                        ForEach(LengthUnit.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section {
                    ForEach(MeasurementKind.allCases) { field($0) }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if !wrong.isEmpty {
                            Text("Check the number and the unit: \(wrong.map { $0.title.lowercased() }.formatted(.list(type: .and))).")
                                .foregroundStyle(Theme.bad)
                        }
                        Text("Fill in only what you want. Measuring at the same time of day, with the tape flat and not tight, makes the numbers easier to compare. Body fat readings from scales are estimates.")
                    }
                }
                if let error { Section { InlineError(message: error) { save() } } }
            }
            .disabled(saving)
            .keyboardDoneButton()
            .navigationTitle("Log measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(saving || typed.isEmpty || !wrong.isEmpty)
                }
            }
        }
    }

    private func field(_ kind: MeasurementKind) -> some View {
        HStack {
            Text(kind.title)
            Spacer()
            TextField("–", text: Binding(get: { texts[kind] ?? "" }, set: { texts[kind] = $0 }))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
                .accessibilityLabel("\(kind.title) in \(kind.spokenUnit(unit))")
            Text(kind.symbol(unit)).foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }

    private func save() {
        let rows = typed.compactMap { kind in
            kind.parse(text(kind), unit).map { BodyMeasurementRow(userId: userId, measuredAt: date, kind: kind, value: $0) }
        }
        guard !rows.isEmpty, rows.count == typed.count else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                try await Backend.shared.insertMeasurements(rows)
                await onSaved()
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}
