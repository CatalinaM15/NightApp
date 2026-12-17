import SwiftUI
import WidgetKit

struct TodaysCardsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeBase.TodaysCards", provider: RightNowProvider()) { entry in
            TodaysCardsWidgetView(entry: entry)
                .containerBackground(JournalPalette.card, for: .widget)
                .widgetURL(HomeBaseWidgetLink.page("cards", date: entry.date))
        }
        .configurationDisplayName("Today’s Cards")
        .description("Your selected activities and experiment progress.")
        .supportedFamilies([.systemMedium])
    }
}
