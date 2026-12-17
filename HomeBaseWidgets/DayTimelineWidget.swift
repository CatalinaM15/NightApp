import SwiftUI
import WidgetKit

struct DayTimelineWidget: Widget {
    static let kind = "HomeBase.DayTimeline"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: RightNowProvider()) { entry in
            DayTimelineWidgetView(entry: entry)
                .containerBackground(JournalPalette.plannerCream, for: .widget)
                .widgetURL(HomeBaseWidgetLink.timeline(on: entry.date))
        }
        .configurationDisplayName("Day Timeline")
        .description("Your day in icons, activities, and times.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}
