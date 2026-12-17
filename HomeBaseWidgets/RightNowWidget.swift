import SwiftUI
import WidgetKit

struct RightNowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: RightNowSnapshotStore.widgetKind, provider: RightNowProvider()) { entry in
            RightNowWidgetView(entry: entry)
                .containerBackground(JournalPalette.plannerCream, for: .widget)
                .widgetURL(HomeBaseWidgetLink.timeline(on: entry.date, addTask: entry.state?.current.isEmpty == true))
        }
        .configurationDisplayName("Right Now")
        .description("Your current activity, free time, and what’s next.")
        .supportedFamilies([.systemSmall])
    }
}
