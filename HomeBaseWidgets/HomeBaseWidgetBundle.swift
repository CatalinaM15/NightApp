import SwiftUI
import WidgetKit

@main
struct HomeBaseWidgetBundle: WidgetBundle {
    var body: some Widget {
        RightNowWidget()
        DayTimelineWidget()
        ComingDueWidget()
        TodaysCardsWidget()
        DailyWidget()
    }
}
