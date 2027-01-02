import NutraCore
import PhotosUI
import SwiftUI
import UIKit

/// Photo of a Nutrition Facts label -> read on the phone -> the numbers to check -> an own food, a diary entry, or both.
struct LabelScanSheet: View {
    let meal: Meal
    let date: Date
    var onLogged: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    private enum Phase { case capture, reading, check(LabelReading, UIImage), failed(String) }
    @State private var phase = Phase.capture
    @State private var picked: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .capture:
                    LabelCamera(onImage: read, onCancel: { dismiss() }) { photoPicker }
                case .reading:
                    ProgressView("Reading the label...")
                case .check(let reading, let photo):
                    LabelCheckView(reading: reading, photo: photo, meal: meal, date: date,
                                   onScanAgain: { phase = .capture }, onLogged: { onLogged(); dismiss() })
                case .failed(let message):
                    failure(message)
                }
            }
            .navigationTitle("Scan a nutrition label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { if canPick { photoPicker.labelStyle(.iconOnly) } }
            }
            .onChange(of: picked) { _, item in
                if let item { load(item) }
            }
        }
    }

    private var canPick: Bool {
        switch phase {
        case .capture, .failed: return true
        case .reading, .check: return false
        }
    }

    /// iOS shows the photos itself and hands over only the chosen one, so no photo library permission is needed.
    private var photoPicker: some View {
        PhotosPicker(selection: $picked, matching: .images) { Label("Choose a photo", systemImage: "photo.on.rectangle") }
    }

    private func load(_ item: PhotosPickerItem) {
        picked = nil  // so the same photo can be chosen again
        phase = .reading
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                read(image)
            } else {
                phase = .failed("Couldn't open that photo. Try another one.")
            }
        }
    }

    private func read(_ image: UIImage) {
        phase = .reading
        Task {
            let reading = await Task.detached(priority: .userInitiated) { try? LabelOCR.read(image) }.value
            if let reading {
                phase = .check(reading, image)
            } else {
                phase = .failed("Couldn't read a nutrition label in that photo. Hold the phone upright and close to the label, keep it flat and avoid glare. Only labels in English can be read.")
            }
        }
    }

    private func failure(_ message: String) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Text(message).multilineTextAlignment(.center)
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Try again") { phase = .capture }.buttonStyle(.borderedProminent).tint(Theme.accent)
                } else {
                    photoPicker.buttonStyle(.borderedProminent).tint(Theme.accent)
                }
                NavigationLink("Type it in instead") { CreateFoodView(onSaved: { dismiss() }) }.buttonStyle(.bordered)
            }
            .padding()
        }
    }
}
