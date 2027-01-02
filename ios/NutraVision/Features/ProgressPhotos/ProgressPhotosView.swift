import AVFoundation
import NutraCore
import PhotosUI
import SwiftUI
import UIKit

/// Photos only this iPhone has. People with a weight caution or under 18 aren't offered new ones, but can always see and
/// delete what they already have.
struct ProgressPhotosView: View {
    let userId: UUID

    private enum Offer: Equatable { case checking, allowed, blocked(BodyToolBlock), failed(String) }

    @Environment(AppModel.self) private var app
    @AppStorage(WeightUnit.storageKey) private var weightUnit = WeightUnit.localDefault
    @State private var lock: PhotoLock
    @State private var offer = Offer.checking
    @State private var photos: [ProgressPhoto] = []
    @State private var error: String?
    @State private var picking = false
    @State private var picked: PhotosPickerItem?
    @State private var usingCamera = false
    @State private var cameraOff = false
    /// Waits for the camera to close: a sheet can't open over it.
    @State private var captured: UIImage?
    @State private var draft: PhotoDraft?
    @State private var confirmingDelete = false

    init(userId: UUID) {
        self.userId = userId
        _lock = State(initialValue: PhotoLock(userId: userId))
    }

    var body: some View {
        List {
            if let error { Section { InlineError(message: error) { load() } } }
            offerSection
            if !photos.isEmpty { photoSection }
            keptHere
        }
        .covered(by: lock)
        .navigationTitle("Progress photos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if offer == .allowed, !lock.isLocked { addMenu }
            }
        }
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in if let item { open(item) } }
        .fullScreenCover(isPresented: $usingCamera, onDismiss: {
            if let captured { draft = PhotoDraft(image: captured) }
            captured = nil
        }) {
            BodyCamera { image in
                captured = image
                usingCamera = false
            }
            .ignoresSafeArea()
        }
        .sheet(item: $draft) { draft in
            SavePhotoSheet(draft: draft, userId: userId, onSaved: { load() }).covered(by: lock)
        }
        .alert("Camera access is off", isPresented: $cameraOff) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow it for NutraVision in Settings, or choose a photo instead.")
        }
        .onAppear { load() }  // also after one was deleted on its own screen
        .task { await check() }
    }

    // MARK: Sections

    @ViewBuilder private var offerSection: some View {
        switch offer {
        case .checking:
            if photos.isEmpty { EmptyNote("", loaded: false, failed: false) }
        case .failed(let message):
            Section { InlineError(message: message) { Task { await check() } } }
        case .blocked(let block):
            Section {
                Text(block.text(for: .progressPhotos) { weightUnit.format(kg: $0) }).font(.subheadline)
                if !photos.isEmpty { Text("You can still see and delete the photos you have.").font(.subheadline) }
            }
        case .allowed:
            if photos.isEmpty {
                ContentUnavailableView {
                    Label("No photos", systemImage: "photo.on.rectangle")
                } description: {
                    Text("If you like, keep photos here to compare later. This is up to you, and everything else works without them.")
                } actions: {
                    addMenu
                }
            }
        }
    }

    private var photoSection: some View {
        Section {
            if offer == .allowed, photos.count > 1 {
                NavigationLink("Compare two dates") { ComparePhotosView(photos: photos, lock: lock) }
            }
            ForEach(photos) { photo in
                NavigationLink {
                    PhotoView(photo: photo, lock: lock)
                } label: {
                    HStack(spacing: 12) {
                        PhotoImage(url: photo.url, maxPixels: 300, fills: true)
                            .frame(width: 64, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .accessibilityHidden(true)
                        Text(photo.takenAt, format: .dateTime.day().month().year())
                    }
                }
                .accessibilityLabel("Photo from \(photo.takenAt.formatted(date: .long, time: .omitted))")
                .swipeActions {
                    Button(role: .destructive) { delete(photo) } label: { Label("Delete", systemImage: "trash") }
                }
            }
        }
    }

    private var keptHere: some View {
        Section {
            Label("Your photos stay on this iPhone. They are never uploaded, and nobody else can see them, including your doctor and NutraVision.",
                  systemImage: "iphone")
            Label("They aren't in iCloud or any other backup. If you lose, reset or replace this iPhone, or delete the app, they are gone for good.",
                  systemImage: "exclamationmark.triangle")
            Label("Deleting your account on this iPhone deletes them too. Signing out keeps them for when you sign in again.", systemImage: "trash")
            if offer == .allowed || lock.isOn || !photos.isEmpty {
                Toggle("Lock with Face ID or passcode", isOn: Binding(get: { lock.isOn }, set: { on in Task { await lock.set(on) } }))
                    .tint(Theme.accent).disabled(lock.asking)
                if let error = lock.error { Text(error).foregroundStyle(Theme.bad) }
            }
            if !photos.isEmpty {
                Button("Delete all photos", role: .destructive) { confirmingDelete = true }
                    .confirmationDialog("Delete all progress photos?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                        Button("Delete \(counted(photos.count, "photo"))", role: .destructive) { deleteAll() }
                    } message: {
                        Text("There is no other copy. This can't be undone.")
                    }
            }
        }
        .font(.subheadline)
    }

    private var addMenu: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take a photo", systemImage: "camera") {
                    // The system camera would open on a black screen and not say why.
                    if [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: .video)) {
                        cameraOff = true
                    } else {
                        usingCamera = true
                    }
                }
            }
            Button("Choose a photo", systemImage: "photo.on.rectangle") { picking = true }
        } label: {
            Label("Add photo", systemImage: "plus")
        }
    }

    // MARK: Actions

    private func check() async {
        do {
            let block = try await app.block(for: .progressPhotos)
            offer = block.map { Offer.blocked($0) } ?? Offer.allowed
        } catch {
            if Task.isCancelled { return }
            // Not knowing is no reason to offer them.
            offer = .failed("Couldn't check your account, so new photos are off for now. \(error.localizedDescription)")
        }
    }

    private func load() {
        do {
            photos = try ProgressPhotoStore.all(userId: userId)
            error = nil
        } catch {
            self.error = "Couldn't read your photos. \(error.localizedDescription)"
        }
    }

    private func open(_ item: PhotosPickerItem) {
        picked = nil  // so the same photo can be chosen again
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                draft = PhotoDraft(image: image)
            } else {
                error = "Couldn't open that photo. Try another one."
            }
        }
    }

    private func delete(_ photo: ProgressPhoto) {
        do {
            try ProgressPhotoStore.delete(photo)
            load()
        } catch {
            self.error = "Couldn't delete the photo. \(error.localizedDescription)"
        }
    }

    private func deleteAll() {
        do {
            try ProgressPhotoStore.deleteAll(userId: userId)
            load()
        } catch {
            self.error = "Couldn't delete every photo. \(error.localizedDescription)"
        }
    }
}

private struct PhotoDraft: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// The date can be changed, for a photo taken earlier.
private struct SavePhotoSheet: View {
    let draft: PhotoDraft
    let userId: UUID
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)
                    Image(uiImage: draft.image).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 360)
                        .accessibilityLabel("The photo to save")
                } footer: {
                    Text("Saved only on this iPhone. There is no backup.")
                }
                if let error { Section { InlineError(message: error) { save() } } }
            }
            .navigationTitle("Save photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving) }
            }
        }
    }

    private func save() {
        saving = true
        let (image, date, userId) = (draft.image, self.date, self.userId)
        Task {
            defer { saving = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try ProgressPhotoStore.add(image, takenAt: date, userId: userId)
                }.value
                onSaved()
                dismiss()
            } catch {
                self.error = "Couldn't save the photo. \(error.localizedDescription)"
            }
        }
    }
}

/// The system camera. `onDone` gets nil when it's closed without a photo.
private struct BodyCamera: UIViewControllerRepresentable {
    let onDone: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onDone: (UIImage?) -> Void

        init(onDone: @escaping (UIImage?) -> Void) { self.onDone = onDone }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onDone(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onDone(nil) }
    }
}
