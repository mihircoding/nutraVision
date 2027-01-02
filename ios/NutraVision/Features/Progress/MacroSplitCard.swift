import NutraCore
import SwiftUI
import UIKit

/// Where the calories came from: one bar split in three, and each share against the targets' own split.
struct MacroSplitCard: View {
    let split: MacroSplit
    let target: MacroSplit?

    private struct Part: Identifiable {
        let name: String
        let share: Double
        let goal: Double?
        let color: Color
        var id: String { name }
    }

    // Checked for color blindness and contrast, in light and dark.
    private static let proteinColor = adaptive(light: 0x0D9488, dark: 0x14A396)
    private static let carbsColor = adaptive(light: 0xD97706, dark: 0xD97706)
    private static let fatColor = adaptive(light: 0x7C3AED, dark: 0x9D7BF5)

    private static func adaptive(light: Int, dark: Int) -> Color {
        func color(_ hex: Int) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        let lightColor = color(light), darkColor = color(dark)
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? darkColor : lightColor })
    }

    private var parts: [Part] {
        [Part(name: "Protein", share: split.protein, goal: target?.protein, color: Self.proteinColor),
         Part(name: "Carbs", share: split.carbs, goal: target?.carbs, color: Self.carbsColor),
         Part(name: "Fat", share: split.fat, goal: target?.fat, color: Self.fatColor)]
    }

    var body: some View {
        ReportCard(title: "Where the calories came from") {
            bar
            ForEach(parts) { part in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(part.color).frame(width: 12, height: 12).accessibilityHidden(true)
                    ReportLine(name: part.name, value: percent(part.share), detail: part.goal.map { "Plan: \(percent($0))" })
                }
            }
        }
    }

    private var bar: some View {
        GeometryReader { space in
            let shown = parts.filter { $0.share > 0 }
            let width = max(space.size.width - 2 * CGFloat(shown.count - 1), 0)
            HStack(spacing: 2) {
                ForEach(shown) { part in
                    RoundedRectangle(cornerRadius: 4).fill(part.color).frame(width: width * part.share)
                }
            }
        }
        .frame(height: 20)
        .accessibilityHidden(true)  // the lines below say the same
    }

    private func percent(_ share: Double) -> String { share.formatted(.percent.precision(.fractionLength(0))) }
}
