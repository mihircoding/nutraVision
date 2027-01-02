import SwiftUI

/// For the patient: which doctor looked at their records, and when.
struct AccessLogView: View {
    @State private var rows: [AccessLogRow] = []
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        List {
            if let error {
                Section { InlineError(message: error) { Task { await load() } } }
            }
            Section {
                if rows.isEmpty { EmptyNote("No doctor has looked yet", loaded: loaded, failed: error != nil) }
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.doctorName).font(.headline)
                        Text(row.action.title)
                        Text(row.viewedAt, format: .dateTime.weekday(.abbreviated).month().day().hour().minute())
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            } footer: {
                Text("Views in the NutraVision app, newest first. Looking again within a few minutes isn't listed twice, and the patient list is listed at most twice a day. To stop a doctor from seeing your records, tap Revoke in Care Team.")
            }
        }
        .navigationTitle("Who viewed my records")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            rows = try await Backend.shared.accessLog()
            error = nil
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        loaded = true
    }
}
