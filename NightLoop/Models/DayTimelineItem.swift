import Foundation

/// Waking up and going to sleep frame the day: shown on the timeline, never pending.
enum DayMarker {
    case wake, sleep

    init?(title: String) {
        switch title.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) {
        case "despertar", "wake", "wake up": self = .wake
        case "dormir", "sleep", "bedtime": self = .sleep
        default: return nil
        }
    }

    var iconName: String { self == .wake ? "sunrise" : "bed.double" }
}

struct DayTimelineItem: Identifiable, Equatable {
    let id: String
    let title: String
    let iconName: String
    let startDate: Date
    let endDate: Date
    let subtitle: String
    var scheduledTaskID: UUID? = nil

    var calendarID: String? = nil

    var occurrenceID: String? = nil

    /// Only HomeBase tasks: a calendar event keeps its own look.
    var dayMarker: DayMarker? { scheduledTaskID == nil ? nil : DayMarker(title: title) }

    static func occurrences(_ occurrences: [ScheduledTaskOccurrence]) -> [Self] {
        occurrences.map {
            Self(id: "occurrence-\($0.id)", title: $0.draft.title, iconName: DayMarker(title: $0.draft.title)?.iconName ?? $0.draft.iconName,
                startDate: $0.draft.startDate, endDate: $0.draft.startDate.addingTimeInterval(Double($0.draft.durationMinutes) * 60),
                subtitle: $0.isRecurring ? "Repeating task" : "Task", scheduledTaskID: $0.task.id, occurrenceID: $0.id)
        }
    }

    static func tasks(_ tasks: [ScheduledTask]) -> [Self] {
        tasks.map {
            Self(id: "task-\($0.id.uuidString)", title: $0.title, iconName: DayMarker(title: $0.title)?.iconName ?? $0.iconName,
                startDate: $0.startDate, endDate: $0.endDate,
                subtitle: $0.isCompleted ? "Completed" : "Task", scheduledTaskID: $0.id)
        }
    }

    static func appointments(_ events: [NightLoopCalendarEvent]) -> [Self] {
        events.filter { !$0.isAllDay }.map {
            Self(id: $0.id, title: $0.title, iconName: $0.taskIcon ?? "calendar", startDate: $0.startDate,
                 endDate: $0.endDate, subtitle: $0.calendarTitle, calendarID: $0.calendarID)
        }
    }
}
