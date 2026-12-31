import SwiftUI
import WidgetKit

struct ComingDueWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeBase.ComingDue", provider: RightNowProvider()) { entry in
            ComingDueWidgetView(entry: entry)
                .containerBackground(JournalPalette.plannerCream, for: .widget)
                .widgetURL(HomeBaseWidgetLink.page("personalMaintenance", date: entry.date))
        }
        .configurationDisplayName("Coming Due")
        .description("Care and maintenance due soon or overdue.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
