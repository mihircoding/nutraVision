import NutraCore
import UIKit
import Vision

/// Finds the text in a photo of a nutrition label with Apple's text recognition. It runs on the phone: nothing is sent.
enum LabelOCR {
    /// Nil when there is no nutrition label in the photo. Slow: call it off the main thread.
    static func read(_ image: UIImage) throws -> LabelReading? {
        guard let photo = image.cgImage else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false  // it turns amounts into words
        try VNImageRequestHandler(cgImage: photo, orientation: orientation(of: image)).perform([request])
        return LabelReader.read((request.results ?? []).compactMap(text(of:)))
    }

    /// Vision counts from the bottom left, `LabelText` from the top left.
    private static func text(of found: VNRecognizedTextObservation) -> LabelText? {
        guard let best = found.topCandidates(1).first else { return nil }
        return LabelText(best.string,
                         minX: Double(min(found.topLeft.x, found.bottomLeft.x)), maxX: Double(max(found.topRight.x, found.bottomRight.x)),
                         leftY: 1 - Double(found.topLeft.y + found.bottomLeft.y) / 2, rightY: 1 - Double(found.topRight.y + found.bottomRight.y) / 2,
                         height: Double(abs(found.topLeft.y - found.bottomLeft.y)))
    }

    private static func orientation(of image: UIImage) -> CGImagePropertyOrientation {
        switch image.imageOrientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
