import NutraCore
import PhotosUI
import SwiftUI
import UIKit

/// Camera (or a photo the user picks) -> analyze-food -> MealEstimateCard -> one food_logs row per item.
struct PhotoScanSheet: View {
    @State private var meal: Meal
    let date: Date
    var onLogged: () -> Void = {}

    init(meal: Meal, date: Date, onLogged: @escaping () -> Void = {}) {
        _meal = State(initialValue: meal)
        self.date = date
        self.onLogged = onLogged
    }

    @Environment(\.dismiss) private var dismiss

    private enum Phase { case capture, analyzing, result, failed(String) }
    @State private var phase = Phase.capture
    @State private var jpeg: Data?
    @State private var entries: [MealEntry] = []
    @State private var notes = ""
    @State private var scanId = UUID()
    /// What the person types about the photo for a second look.
    @State private var note = ""
    @State private var recheckError: String?
    @State private var picked: PhotosPickerItem?
    @AppStorage(AIConsent.key) private var aiConsent = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .capture:
                    PhotoCapture(onImage: analyze, onCancel: { dismiss() }) { photoPicker }
                case .analyzing:
                    ProgressView("Analyzing your food...")
                case .result:
                    result
                case .failed(let message):
                    failure(message, canRetry: jpeg != nil)
                }
            }
            .navigationTitle("Photo scan")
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

    private var result: some View {
        ScrollView {
            if !notes.isEmpty {
                Text(notes).font(.footnote).foregroundStyle(.secondary).padding([.horizontal, .top])
            }
            MealEstimateCard(entries: $entries, meal: $meal, date: date, scanId: scanId,
                             hint: "A photo can't show everything. Check the portions, and add any oil, butter or sauce.",
                             onLogged: { onLogged(); dismiss() }, onSkip: { dismiss() })
            VStack(alignment: .leading, spacing: 8) {
                Text("Still not right?").font(.headline)
                noteField
                Text("Checking again uses one of today's AI scans and replaces the foods it found. Foods you added stay.")
                    .font(.footnote).foregroundStyle(.secondary)
                if let recheckError { Text(recheckError).font(.footnote).foregroundStyle(Theme.bad) }
                Button("Check the photo again") { runAnalysis() }
                    .buttonStyle(.bordered)
                    .disabled(!MealText.isUsable(note))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
    }

    private var noteField: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Fried in butter, large plate...", text: $note, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Note about the food")
                .onChange(of: note) { _, new in note = MealText.clipped(new, to: MealText.noteLimit) }
            Text("The note is sent with the photo. Write only about the food, no names or health details.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    /// Only after the user has agreed to photos going to the AI, and never while one is being analyzed.
    private var canPick: Bool {
        switch phase {
        case .capture, .failed: return aiConsent
        case .analyzing, .result: return false
        }
    }

    /// iOS shows the photos itself and hands over only the chosen one, so no photo library permission is needed.
    private var photoPicker: some View {
        PhotosPicker(selection: $picked, matching: .images) { Label("Choose a photo", systemImage: "photo.on.rectangle") }
    }

    private func load(_ item: PhotosPickerItem) {
        picked = nil  // so the same photo can be chosen again
        jpeg = nil
        startOver()
        phase = .analyzing
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                analyze(image)
            } else {
                phase = .failed("Couldn't open that photo. Try another one.")
            }
        }
    }

    private func failure(_ message: String, canRetry: Bool) -> some View {
        VStack(spacing: 12) {
            Text(message).multilineTextAlignment(.center).foregroundStyle(Theme.bad)
            if canRetry { noteField.padding(.vertical) }
            if canRetry { Button("Retry") { runAnalysis() }.buttonStyle(.borderedProminent).tint(Theme.accent) }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Retake") { phase = .capture }.buttonStyle(.bordered)
            }
        }
        .padding()
    }

    private func analyze(_ image: UIImage) {
        guard let data = ImagePrep.jpegForUpload(image) else {
            phase = .failed("Couldn't read that photo. Try again.")
            return
        }
        jpeg = data
        startOver()
        runAnalysis()
    }

    private func startOver() {
        entries = []
        note = ""
        recheckError = nil
    }

    private func runAnalysis() {
        guard let jpeg else { return }
        phase = .analyzing
        recheckError = nil
        Task {
            do {
                let found = try await Backend.shared.analyzePhoto(jpeg: jpeg, note: note)
                if found.isFood && !found.items.isEmpty {
                    entries = found.items.map(MealEntry.init(scanned:)) + entries.filter(\.isAdded)
                    notes = found.notes
                    scanId = UUID()
                    phase = .result
                } else {
                    failed(found.notes.isEmpty ? "No food found in that photo." : found.notes)
                }
            } catch {
                failed(error.localizedDescription)
            }
        }
    }

    /// A second look that fails leaves the first answer as it was.
    private func failed(_ message: String) {
        if entries.isEmpty {
            phase = .failed(message)
        } else {
            recheckError = message
            phase = .result
        }
    }
}
