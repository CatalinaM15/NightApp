import Foundation

enum ScheduledTaskError: LocalizedError, Equatable {
    case emptyTitle, invalidDuration, invalidDate, invalidIcon, invalidRepeat, scheduleChanged, invalidSeriesDrag

    var errorDescription: String? {
        switch self {
        case .emptyTitle: "Give the task a title."
        case .invalidDuration: "Choose a duration between 1 and 1,440 minutes."
        case .invalidDate: "Choose a valid start date and time."
        case .invalidIcon: "Choose an icon from the picker."
        case .invalidRepeat: "Choose valid repeat days."
        case .scheduleChanged: "The schedule changed again. This move can no longer be undone safely."
        case .invalidSeriesDrag: "Choose Just this occurrence for an overnight or moved occurrence. Use the editor to change the series start date."
        }
    }
}
