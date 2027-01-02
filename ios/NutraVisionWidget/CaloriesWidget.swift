import NutraCore
import SwiftUI
import WidgetKit

/// Calories left today. It draws only what the app last saved: no network and no sign-in here.
@main
struct CaloriesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CaloriesToday", provider: CaloriesProvider()) { entry in
            CaloriesWidgetView(content: entry.content)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Calories today")
        .description("What's left of today's calories and the nutrients you watch. The wider one also has buttons to add food.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct CaloriesEntry: TimelineEntry {
    let date: Date
    let content: WidgetContent
}

struct CaloriesProvider: TimelineProvider {
    /// Made-up numbers for the widget gallery.
    private static let sample = CaloriesEntry(date: Date(), content: WidgetContent(
        WidgetSnapshot(owner: UUID(), day: Date(), foods: [Nutrients(kcal: 1360, proteinG: 62, carbsG: 150, fatG: 41)], exerciseKcal: 0,
                       plan: IntakePlan(targets: .defaults, sex: .unspecified)), at: Date()))

    func placeholder(in context: Context) -> CaloriesEntry { Self.sample }

    func getSnapshot(in context: Context, completion: @escaping (CaloriesEntry) -> Void) {
        completion(context.isPreview ? Self.sample : CaloriesEntry(date: Date(), content: WidgetContent(WidgetStore.load(), at: Date())))
    }

    /// The app reloads the widgets when something changes; on its own, only the day ends.
    func getTimeline(in context: Context, completion: @escaping (Timeline<CaloriesEntry>) -> Void) {
        let snapshot = WidgetStore.load()
        let entries = WidgetContent.moments(from: Date()).map { CaloriesEntry(date: $0, content: WidgetContent(snapshot, at: $0)) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}
