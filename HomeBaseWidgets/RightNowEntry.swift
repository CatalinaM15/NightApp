import WidgetKit

struct RightNowEntry: TimelineEntry {
    let date: Date
    let state: RightNowState?
    var snapshot: RightNowSnapshot? = nil
}
