import SwiftUI
import UIKit

/// Two photos next to each other: the oldest and the newest until others are chosen.
struct ComparePhotosView: View {
    /// Newest first, at least two.
    let photos: [ProgressPhoto]
    let lock: PhotoLock

    @State private var left: ProgressPhoto?
    @State private var right: ProgressPhoto?

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 8) {
                side(left ?? photos.last, "First photo", $left)
                side(right ?? photos.first, "Second photo", $right)
            }
            .padding()
        }
        .covered(by: lock)
        .navigationTitle("Compare")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func side(_ photo: ProgressPhoto?, _ name: String, _ choice: Binding<ProgressPhoto?>) -> some View {
        if let photo {
            VStack(spacing: 8) {
                Menu {
                    ForEach(photos) { other in
                        Button(other.takenAt.formatted(date: .abbreviated, time: .omitted)) { choice.wrappedValue = other }
                    }
                } label: {
                    Label(photo.takenAt.formatted(date: .abbreviated, time: .omitted), systemImage: "chevron.up.chevron.down")
                        .font(.subheadline)
                }
                .accessibilityLabel(name)
                .accessibilityValue(photo.takenAt.formatted(date: .long, time: .omitted))
                PhotoImage(url: photo.url, maxPixels: 1200)
                    .accessibilityElement()
                    .accessibilityLabel("\(name), \(photo.takenAt.formatted(date: .long, time: .omitted))")
                    .accessibilityAddTraits(.isImage)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

struct PhotoView: View {
    let photo: ProgressPhoto
    let lock: PhotoLock

    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let error { Text(error).font(.footnote).foregroundStyle(Theme.bad).padding() }
            PhotoImage(url: photo.url, maxPixels: 2048)
                .accessibilityElement()
                .accessibilityLabel("Photo from \(photo.takenAt.formatted(date: .long, time: .omitted))")
                .accessibilityAddTraits(.isImage)
        }
        .covered(by: lock)
        .navigationTitle(photo.takenAt.formatted(date: .abbreviated, time: .omitted))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if !lock.isLocked {
                    Button(role: .destructive) { confirming = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete photo")
                }
            }
        }
        .confirmationDialog("Delete this photo?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Delete photo", role: .destructive) {
                do {
                    try ProgressPhotoStore.delete(photo)
                    dismiss()
                } catch {
                    self.error = "Couldn't delete the photo. \(error.localizedDescription)"
                }
            }
        } message: {
            Text("There is no other copy. This can't be undone.")
        }
    }
}

/// Reads the file off the main thread.
struct PhotoImage: View {
    let url: URL
    let maxPixels: Int
    var fills = false

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                if fills {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            } else if failed {
                Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .task(id: url) {
            let (url, maxPixels) = (self.url, self.maxPixels)
            let loaded = await Task.detached(priority: .userInitiated) { ProgressPhotoStore.image(at: url, maxPixels: maxPixels) }.value
            if Task.isCancelled { return }
            image = loaded
            failed = loaded == nil
        }
    }
}
