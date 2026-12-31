import SwiftUI

/// One nutrient against its target; turns red above 100% when `warnOver` is set (sodium, sat fat).
struct MacroCard: View {
    let title: String
    let value: Double
    let target: Double
    let unit: String
    var warnOver = false
    /// Show "–" while today's food is still loading.
    var loaded = true
    /// Why the value may be too low.
    var note: String?

    private var fraction: Double { target > 0 ? value / target : 0 }
    private var over: Bool { warnOver && fraction > 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Text(loaded ? "\(Int(value.rounded())) \(unit)" : "–")
                .font(.headline)
                .foregroundStyle(over ? Theme.bad : Color.primary)
            ProgressView(value: min(fraction, 1)).tint(over ? Theme.bad : Theme.accent)
            Text("of \(Int(target.rounded())) \(unit)").font(.caption2).foregroundStyle(.secondary)
            if loaded, let note { Text(note).font(.caption2).foregroundStyle(Theme.moderation) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
