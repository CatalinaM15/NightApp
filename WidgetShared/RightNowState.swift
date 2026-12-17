import Foundation

struct RightNowState {
    let current: [RightNowActivity]
    let next: RightNowActivity?
    let freeUntil: Date?
    let calendarAvailable: Bool
}
