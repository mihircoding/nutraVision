import NutraCore
import UIKit

/// The monthly review as a PDF, written only when the person shares it and removed afterwards.
@MainActor
enum MonthlyReviewFile {
    private static let marker = "monthly-review-"

    static func write(_ review: MonthlyReview, month: DayWindow, period: String, note: String) throws -> URL {
        remove()  // one left behind when the app was closed while sharing
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(marker)\(DayKey.key(for: month.start).prefix(7)).pdf")
        try pdf(review, period: period, note: note).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }

    /// So that no copy of health data stays on the phone.
    static func remove() {
        let folder = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(marker) { try? FileManager.default.removeItem(at: file) }
    }

    /// Black on white whatever the phone's appearance, continuing on another page when it's long.
    private static func pdf(_ review: MonthlyReview, period: String, note: String) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595, height: 792)  // fits both A4 and US Letter
        let margin: CGFloat = 48
        let width = page.width - 2 * margin
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            var y = margin
            func draw(_ text: String, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = .black,
                      before: CGFloat = 0, keepWithNext: CGFloat = 0) {
                let string = NSAttributedString(string: text, attributes: [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                                           .foregroundColor: color])
                let box = string.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                              options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                let height = ceil(box.height)
                if y > margin { y += before }
                if y + height + keepWithNext > page.height - margin {
                    context.beginPage()
                    y = margin
                }
                string.draw(with: CGRect(x: margin, y: y, width: width, height: height),
                            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += height + 2
            }
            draw("Monthly review", size: 12, color: .darkGray)
            draw(period, size: 20, weight: .bold)
            for section in review.sections {
                draw(section.title, size: 13, weight: .semibold, before: 12, keepWithNext: 20)
                for line in section.lines { draw(line, size: 11) }
            }
            draw(note, size: 9, color: .darkGray, before: 16)
        }
    }
}
