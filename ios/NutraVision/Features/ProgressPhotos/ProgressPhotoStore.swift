import Foundation
import ImageIO
import UIKit

struct ProgressPhoto: Identifiable, Hashable, Sendable {
    let url: URL
    let takenAt: Date
    var id: String { url.lastPathComponent }
}

/// Progress photos, kept only on this iPhone: one folder per account, files that can't be read while the phone is locked,
/// left out of backups, and never sent anywhere.
enum ProgressPhotoStore {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    private static let root = URL.applicationSupportDirectory.appending(path: "ProgressPhotos", directoryHint: .isDirectory)
    private static func folder(_ userId: UUID) -> URL { root.appending(path: userId.uuidString, directoryHint: .isDirectory) }

    /// Newest first.
    static func all(userId: UUID) throws -> [ProgressPhoto] {
        let folder = folder(userId)
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return files.compactMap(photo(at:)).sorted { ($0.takenAt, $0.id) > ($1.takenAt, $1.id) }
    }

    static func hasPhotos(userId: UUID) -> Bool { !((try? all(userId: userId)) ?? []).isEmpty }

    /// The file name holds the date: "1767312000_<uuid>.jpg".
    private static func photo(at url: URL) -> ProgressPhoto? {
        guard url.pathExtension == "jpg", let seconds = url.lastPathComponent.split(separator: "_").first.flatMap({ TimeInterval($0) })
        else { return nil }
        return ProgressPhoto(url: url, takenAt: Date(timeIntervalSince1970: seconds))
    }

    /// A reduced copy without the location or other camera details. Slow: call it off the main thread.
    static func add(_ image: UIImage, takenAt: Date, userId: UUID) throws {
        let size = image.size
        let scale = min(1, 2048 / max(size.width, size.height, 1))
        let target = CGSize(width: max(1, (size.width * scale).rounded()), height: max(1, (size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1  // pixels, not points
        let copy = UIGraphicsImageRenderer(size: target, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        guard let data = copy.jpegData(compressionQuality: 0.85) else { throw Failure(errorDescription: "Couldn't read that photo. Try another one.") }

        let folder = folder(userId)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
        // Before the first photo is in it, so that none can reach a backup. This covers everything inside.
        var outOfBackup = URLResourceValues()
        outOfBackup.isExcludedFromBackup = true
        var excluded = root
        try excluded.setResourceValues(outOfBackup)
        let name = "\(Int(takenAt.timeIntervalSince1970))_\(UUID().uuidString).jpg"
        try data.write(to: folder.appending(path: name), options: [.atomic, .completeFileProtection])
    }

    static func delete(_ photo: ProgressPhoto) throws {
        guard FileManager.default.fileExists(atPath: photo.url.path) else { return }
        try FileManager.default.removeItem(at: photo.url)
    }

    static func deleteAll(userId: UUID) throws {
        let folder = folder(userId)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// For account deletion: the photos and the lock setting.
    static func forget(userId: UUID) {
        try? deleteAll(userId: userId)
        UserDefaults.standard.removeObject(forKey: PhotoLock.key(userId))
    }

    /// Only as large as needed, so a long list doesn't fill the memory. Slow: call it off the main thread.
    static func image(at url: URL, maxPixels: Int) -> UIImage? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixels,
                       kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: image)
    }
}
