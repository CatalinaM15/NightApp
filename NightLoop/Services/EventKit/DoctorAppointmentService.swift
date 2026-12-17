import EventKit
import SwiftData

@MainActor
enum DoctorAppointmentService {
    static func sameDayEnd(start: Date, endTime: Date, calendar: Calendar = .autoupdatingCurrent) throws -> Date {
        guard start.timeIntervalSinceReferenceDate.isFinite, endTime.timeIntervalSinceReferenceDate.isFinite else {
            throw CalendarSyncError.invalidDates
        }
        let clock = calendar.dateComponents([.hour, .minute], from: endTime)
        guard let hour = clock.hour, let minute = clock.minute,
              let end = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start),
              calendar.isDate(start, inSameDayAs: end), end > start else { throw CalendarSyncError.invalidDates }
        return end
    }

    static func saveLocal(item: MaintenanceItem, appointment: DoctorAppointment?, start: Date, end: Date,
                          in context: ModelContext) throws {
        try validate(item: item, appointment: appointment, start: start, end: end)
        try persist(item: item, appointment: appointment, start: start, end: end, eventID: "", calendarID: "", in: context)
    }

    static func availableVisits(on date: Date, calendarID: String, eventStore: EKEventStore) throws -> [EKEvent] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw CalendarSyncError.accessUnavailable }
        guard let calendar = eventStore.calendar(withIdentifier: calendarID),
              let range = Calendar.autoupdatingCurrent.dayRange(containing: date) else { throw CalendarSyncError.invalidDayRange }
        let predicate = eventStore.predicateForEvents(withStart: range.lowerBound, end: range.upperBound, calendars: [calendar])
        return eventStore.events(matching: predicate).filter {
            !$0.isAllDay && $0.status != .canceled && $0.startDate < $0.endDate &&
            Calendar.autoupdatingCurrent.isDate($0.startDate, inSameDayAs: $0.endDate) &&
            !($0.attendees ?? []).contains(where: { $0.isCurrentUser && $0.participantStatus == .declined })
        }.sorted { $0.startDate < $1.startDate }
    }

    static func link(item: MaintenanceItem, appointment: DoctorAppointment?, event: EKEvent,
                     eventStore: EKEventStore, in context: ModelContext) throws {
        guard let calendarID = event.calendar?.calendarIdentifier,
              let current = try availableVisits(on: event.startDate, calendarID: calendarID, eventStore: eventStore).first(where: {
                  $0.eventIdentifier == event.eventIdentifier && $0.startDate == event.startDate
              }), current.endDate == event.endDate else { throw CalendarSyncError.eventChanged }
        try validate(item: item, appointment: appointment, start: current.startDate, end: current.endDate)
        try persist(item: item, appointment: appointment, start: current.startDate, end: current.endDate,
                    eventID: current.eventIdentifier, calendarID: calendarID, in: context)
    }

    private static func validate(item: MaintenanceItem, appointment: DoctorAppointment?, start: Date, end: Date) throws {
        guard item.kind == MaintenanceKind.doctorVisits.rawValue,
              appointment == nil || appointment?.itemID == item.id,
              start.timeIntervalSinceReferenceDate.isFinite, end.timeIntervalSinceReferenceDate.isFinite,
              end > start, Calendar.autoupdatingCurrent.isDate(start, inSameDayAs: end) else { throw CalendarSyncError.invalidDates }
    }

    private static func persist(item: MaintenanceItem, appointment: DoctorAppointment?, start: Date, end: Date,
                                eventID: String, calendarID: String, in context: ModelContext) throws {
        try context.transaction {
            if let appointment {
                appointment.start = start
                appointment.end = end
                appointment.eventID = eventID
                appointment.calendarID = calendarID
            } else {
                context.insert(DoctorAppointment(itemID: item.id, start: start, end: end, eventID: eventID, calendarID: calendarID))
            }
            try context.save()
        }
    }

    static func save(item: MaintenanceItem, appointment: DoctorAppointment?, start: Date, end: Date,
                     calendarID: String, eventStore: EKEventStore, in context: ModelContext) throws {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw CalendarSyncError.accessUnavailable }
        try validate(item: item, appointment: appointment, start: start, end: end)
        guard let calendar = eventStore.calendar(withIdentifier: calendarID), calendar.allowsContentModifications else {
            throw CalendarSyncError.editingLocked
        }
        let createsEvent = appointment?.eventID.isEmpty != false
        let event: EKEvent
        if let appointment, !createsEvent {
            guard let existing = try calendarEvent(for: appointment, eventStore: eventStore) else { throw CalendarSyncError.eventChanged }
            guard existing.calendar.allowsContentModifications else { throw CalendarSyncError.editingLocked }
            event = existing
        } else {
            event = EKEvent(eventStore: eventStore)
            event.title = "Doctor visit: \(item.title)"
        }
        let previousStart = event.startDate
        let previousEnd = event.endDate
        let previousCalendar = event.calendar
        event.startDate = start
        event.endDate = end
        event.calendar = calendar
        try eventStore.save(event, span: .thisEvent)
        do {
            try persist(item: item, appointment: appointment, start: start, end: end,
                        eventID: event.eventIdentifier, calendarID: calendarID, in: context)
        } catch {
            // Restore Calendar if the local save fails, so retrying does not create a duplicate.
            if createsEvent { try eventStore.remove(event, span: .thisEvent) }
            else {
                event.startDate = previousStart
                event.endDate = previousEnd
                event.calendar = previousCalendar
                try eventStore.save(event, span: .thisEvent)
            }
            throw error
        }
    }

    private static func calendarEvent(for appointment: DoctorAppointment, eventStore: EKEventStore) throws -> EKEvent? {
        guard eventStore.event(withIdentifier: appointment.eventID) != nil else { return nil }
        guard let event = try availableVisits(on: appointment.start, calendarID: appointment.calendarID, eventStore: eventStore)
            .first(where: { $0.eventIdentifier == appointment.eventID && $0.startDate == appointment.start }) else {
            throw CalendarSyncError.eventChanged
        }
        return event
    }

    static func cancel(_ appointment: DoctorAppointment, deleteCalendarEvent: Bool = false,
                       eventStore: EKEventStore, in context: ModelContext) throws {
        if !deleteCalendarEvent || appointment.eventID.isEmpty {
            try context.transaction { context.delete(appointment); try context.save() }
            return
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw CalendarSyncError.accessUnavailable }
        let event = try calendarEvent(for: appointment, eventStore: eventStore)
        if let event {
            guard event.calendar.allowsContentModifications else { throw CalendarSyncError.editingLocked }
            try eventStore.remove(event, span: .thisEvent)
        }
        do {
            try context.transaction {
                context.delete(appointment)
                try context.save()
            }
        } catch {
            if let event { try eventStore.save(event, span: .thisEvent) }
            throw error
        }
    }
}
