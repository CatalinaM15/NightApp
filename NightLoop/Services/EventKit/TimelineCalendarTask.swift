import EventKit
import Foundation
import SwiftData

@MainActor
enum TimelineCalendarTask {
    static func makeEvent(draft: ScheduledTaskDraft, allDay: Bool, calendar: EKCalendar,
                          eventStore: EKEventStore, civilCalendar: Calendar = .autoupdatingCurrent) throws -> EKEvent {
        let draft = try draft.validated()
        guard calendar.allowsContentModifications else { throw CalendarSyncError.editingLocked }
        let event = EKEvent(eventStore: eventStore)
        event.calendar = calendar
        event.title = draft.title
        event.timeZone = civilCalendar.timeZone
        event.isAllDay = allDay
        event.startDate = allDay ? civilCalendar.startOfDay(for: draft.startDate) : draft.startDate
        if allDay {
            guard let end = civilCalendar.date(byAdding: .day, value: 1, to: event.startDate) else { throw CalendarSyncError.invalidDates }
            // EventKit treats the all-day end date as inclusive.
            event.endDate = end.addingTimeInterval(-1)
        } else {
            event.endDate = draft.startDate.addingTimeInterval(Double(draft.durationMinutes) * 60)
            if draft.repeatWeekdaysMask != 0 {
                let weekdays = RoutineWeekday.allCases.filter { RoutineSchedule.contains($0, in: draft.repeatWeekdaysMask) }
                    .map { EKRecurrenceDayOfWeek(EKWeekday(rawValue: ($0.rawValue + 1) % 7 + 1)!) }
                event.recurrenceRules = [EKRecurrenceRule(recurrenceWith: .weekly, interval: 1, daysOfTheWeek: weekdays,
                    daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil,
                    setPositions: nil, end: nil)]
            }
        }
        var url = URLComponents()
        url.scheme = "homebase"
        url.host = "timeline-task"
        url.queryItems = [URLQueryItem(name: "icon", value: draft.iconName)]
        event.url = url.url
        return event
    }

    static func save(draft: ScheduledTaskDraft, allDay: Bool, calendarID: String, eventStore: EKEventStore,
                     replacingLocalTask: ((EKEvent) throws -> Void)? = nil) throws {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw CalendarSyncError.accessUnavailable }
        guard let calendar = eventStore.calendar(withIdentifier: calendarID) else { throw CalendarSyncError.editingLocked }
        let event = try makeEvent(draft: draft, allDay: allDay, calendar: calendar, eventStore: eventStore)
        try eventStore.save(event, span: .thisEvent)
        do { try replacingLocalTask?(event) }
        catch {
            // Keep the local task if conversion fails, and remove the new event before retrying.
            try eventStore.remove(event, span: .thisEvent)
            throw error
        }
    }

    static func stageReplacement(of occurrence: ScheduledTaskOccurrence, with event: EKEvent, in context: ModelContext) throws {
        guard occurrence.task.modelContext === context, !occurrence.task.isDeleted else { throw ScheduledTaskError.scheduleChanged }
        if occurrence.isRecurring {
            let key = occurrence.id
            guard try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>(predicate: #Predicate { $0.key == key })).first?.isSkipped != true else {
                throw ScheduledTaskError.scheduleChanged
            }
        }
        if let completedAt = occurrence.completedAt {
            let id = NightLoopCalendarEvent.identity(calendarID: event.calendar.calendarIdentifier,
                eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier, start: event.startDate)
            context.insert(CalendarEventCompletion(eventID: id, completedAt: completedAt))
        }
        try ScheduledTaskRecurrenceStore.stageOccurrenceDeletion(occurrence, in: context)
    }

    static func icon(from url: URL?) -> String? {
        guard let url, url.scheme == "homebase", url.host == "timeline-task",
              let icon = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "icon" })?.value,
              ScheduledTaskIcon(rawValue: icon) != nil else { return nil }
        return icon
    }
}
