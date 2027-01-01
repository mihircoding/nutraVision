import NutraCore
import PhotosUI
import SwiftUI
import UIKit

/// Camera (or a photo the user picks) of a restaurant menu -> analyze-menu -> dishes ranked for this person ->
/// one food_logs row for the dish they choose.
struct MenuScanSheet: View {
    let meal: Meal
    let date: Date
    var onLogged: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private enum Phase { case capture, reading, result(MenuScanResult), failed(String) }
    @State private var phase = Phase.capture
    @State private var jpeg: Data?
    @State private var scanId = UUID()
    @State private var picked: PhotosPickerItem?
    @AppStorage(AIConsent.key) private var aiConsent = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .capture:
                    PhotoCapture(onImage: read, onCancel: { dismiss() }) { photoPicker }
                case .reading:
                    VStack(spacing: 12) {
                        ProgressView("Reading the menu...")
                        Text("A long menu can take up to two minutes.").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding()
                case .result(let result):
                    MenuResultsView(result: result, scanId: scanId, meal: meal, date: date,
                                    onScanAgain: { jpeg = nil; phase = .capture },
                                    onLogged: { onLogged(); dismiss() })
                case .failed(let message):
                    failure(message)
                }
            }
            .navigationTitle("Menu scan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { if canPick { photoPicker.labelStyle(.iconOnly) } }
            }
            .onChange(of: picked) { _, item in
                if let item { load(item) }
            }
        }
    }

    /// Only after the user has agreed to photos going to the AI, and never while one is being read.
    private var canPick: Bool {
        switch phase {
        case .capture, .failed: return aiConsent
        case .reading, .result: return false
        }
    }

    /// iOS shows the photos itself and hands over only the chosen one, so no photo library permission is needed.
    private var photoPicker: some View {
        PhotosPicker(selection: $picked, matching: .images) { Label("Choose a photo", systemImage: "photo.on.rectangle") }
    }

    private func load(_ item: PhotosPickerItem) {
        picked = nil  // so the same photo can be chosen again
        jpeg = nil
        phase = .reading
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                read(image)
            } else {
                phase = .failed("Couldn't open that photo. Try another one.")
            }
        }
    }

    private func failure(_ message: String) -> some View {
        VStack(spacing: 12) {
            Text(message).multilineTextAlignment(.center).foregroundStyle(Theme.bad)
            if jpeg != nil { Button("Retry") { analyze() }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Retake") { phase = .capture }.buttonStyle(.bordered)
            }
        }
        .padding()
    }

    private func read(_ image: UIImage) {
        jpeg = nil
        phase = .reading
        Task {
            let data = await Task.detached(priority: .userInitiated) { ImagePrep.menuJpegForUpload(image) }.value
            guard let data else {
                phase = .failed("Couldn't read that photo. Try again.")
                return
            }
            jpeg = data
            analyze()
        }
    }

    private func analyze() {
        guard let jpeg else { return }
        phase = .reading
        Task {
            do {
                let result = try await Backend.shared.analyzeMenu(jpeg: jpeg)
                if !result.isMenu {
                    phase = .failed("That doesn't look like a menu. Try a photo of the page with the dishes on it.")
                } else if result.dishes.isEmpty {
                    phase = .failed("Couldn't read any dishes. Move closer, hold still and avoid glare.")
                } else {
                    scanId = UUID()
                    phase = .result(result)
                }
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }
}
