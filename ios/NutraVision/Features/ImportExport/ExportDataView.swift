import SwiftUI

/// A patient's own data as CSV files, for a spreadsheet, another app or a new doctor. Use as a link's destination or in a
/// sheet's NavigationStack.
struct ExportDataView: View {
    @Environment(AppModel.self) private var app
    @State private var days = 90
    @State private var working = false
    @State private var error: String?
    @State private var files: Files?

    private struct Files: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    var body: some View {
        List {
            Section {
                Picker("Period", selection: $days) {
                    Text("Last 30 days").tag(30)
                    Text("Last 90 days").tag(90)
                    Text("Last year").tag(365)
                    Text("Everything").tag(36_500)
                }
                .disabled(working)
                Button { export() } label: {
                    HStack {
                        Label("Export", systemImage: "square.and.arrow.up")
                        if working { Spacer(); ProgressView() }
                    }
                }
                .disabled(working || app.profile == nil)
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad) }
            } footer: {
                Text("You get one CSV file each for food, weight, exercise, readings with symptoms and drinks, body measurements, fasts, meal plans, and your favorites, saved meals and recipes. They open in any spreadsheet. Files without entries are left out, and photos aren't included.")
            }
            if !DiarySync.shared.changes.isEmpty {
                Section {
                    Text("Some changes haven't synced yet, so the files may not match your account. Sync first if you can.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                Label("These files hold health data. Once shared, NutraVision can't protect them, so only send them to people and apps you trust.",
                      systemImage: "hand.raised")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Export my data")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $files, onDismiss: { DiaryExport.removeFiles() }) { FilesShareSheet(urls: $0.urls) }
    }

    private func export() {
        guard let id = app.profile?.id else { return }
        working = true
        error = nil
        let days = days
        Task {
            defer { working = false }
            do {
                // Asks the server, so that an export is never made from an old copy.
                let profile = try await Backend.shared.currentProfile(id: id)
                let found = [
                    try await DiaryExport.foodFileIfAny(for: profile, days: days),
                    try await DiaryExport.weightsFile(for: profile, days: days),
                    try await DiaryExport.workoutsFile(for: profile, days: days),
                    try await DiaryExport.readingsFileIfAny(for: profile, days: days),
                    try await DiaryExport.measurementsFile(for: profile, days: days),
                    try await DiaryExport.fastsFile(for: profile, days: days),
                    try await DiaryExport.planFile(for: profile, days: days),
                    try await DiaryExport.savedFoodsFile(for: profile),
                ]
                let urls = found.compactMap { $0 }
                guard DiarySync.shared.isConnected else { throw URLError(.networkConnectionLost) }  // parts would be from the copy
                guard !urls.isEmpty else {
                    error = "There is nothing to export for this period."
                    return
                }
                files = Files(urls: urls)
            } catch {
                DiaryExport.removeFiles()
                self.error = error.localizedDescription
            }
        }
    }
}

private struct FilesShareSheet: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
