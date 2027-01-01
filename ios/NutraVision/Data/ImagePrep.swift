import UIKit

enum ImagePrep {
    /// Longest side 1024 px, JPEG quality 0.7: small enough for the analyze-food request.
    static func jpegForUpload(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        return jpeg(image, scale: min(1, 1024 / longest), quality: 0.7)
    }

    /// analyze-menu takes 1.5 million base64 characters, which is 1,125,000 bytes.
    private static let menuMaxBytes = 1_100_000

    /// For small print: as large as Claude reads an image (2576 px on the longest side and 4784 tiles of 28 x 28 px,
    /// beyond which it shrinks it), then only as much smaller as the request needs. Slow: call it off the main thread.
    static func menuJpegForUpload(_ image: UIImage) -> Data? {
        let (width, height) = (image.size.width, image.size.height)
        guard width > 0, height > 0 else { return nil }
        let full = min(1, 2576 / max(width, height), (4784 * 28 * 28 / (width * height)).squareRoot())
        for (shrink, quality) in [(1, 0.7), (1, 0.5), (0.8, 0.6), (0.65, 0.5), (0.5, 0.5), (0.35, 0.5)] as [(CGFloat, CGFloat)] {
            if let data = jpeg(image, scale: full * shrink, quality: quality), data.count <= menuMaxBytes { return data }
        }
        return nil
    }

    private static func jpeg(_ image: UIImage, scale: CGFloat, quality: CGFloat) -> Data? {
        let size = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1  // pixels, not points
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: quality)
    }
}
