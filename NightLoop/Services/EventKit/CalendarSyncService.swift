import AppKit
import EventKit
import Foundation
import SwiftData

enum CalendarSyncError: LocalizedError {
    case accessUnavailable
    case invalidDayRange
    case editingLocked
    case eventChanged
    case invalidDates

    var errorDescription: String? {
        switch self {
        case .accessUnavailable: "Calendar access is unavailable."
        case .editingLocked: "This calendar is locked or read-only."
        case .eventChanged: "This event changed or is no longer available. Refresh the calendar and try again."
        case .invalidDates: "The end must be after the start."
        case .invalidDayRange: "HomeBase could not calculate the selected date range."
        }
    }
}

@MainActor
final class CalendarSyncService: CalendarEventSource {
    var permissionState: CalendarPermissionState { CalendarPermissionManager(eventStore: eventStore).state }

    func requestFullAccess() async throws -> Bool {
        try await CalendarPermissionManager(eventStore: eventStore).requestFullAccess()
    }
    private let eventStore: EKEventStore
    private var lastPermissionState: CalendarPermissionState

    init(eventStore: EKEventStore) {
        self.eventStore = eventStore
        lastPermissionState = CalendarPermissionManager(eventStore: eventStore).state
    }

    func refreshAccess() {
        let current = permissionState
        if current != lastPermissionState {
            eventStore.reset()
            lastPermissionState = current
        }
        if current == .fullAccess { eventStore.refreshSourcesIfNecessary() }
    }

    func availableCalendars() -> [EKCalendar] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return eventStore.calendars(for: .event).sorted {
            ($0.source.title, $0.title) < ($1.source.title, $1.title)
        }
    }

    func reschedule(_ original: NightLoopCalendarEvent, start: Date, end: Date) throws {
        guard permissionState == .fullAccess else { throw CalendarSyncError.accessUnavailable }
        let policy = CalendarEditingPolicy(storedValue: UserDefaults.standard.string(forKey: CalendarEditingPolicy.storageKey) ?? "")
        try Self.validateEdit(original, start: start, end: end, policy: policy)
        guard let calendar = availableCalendars().first(where: { $0.calendarIdentifier == original.calendarID }),
              calendar.allowsContentModifications else { throw CalendarSyncError.editingLocked }
        // Query the original time range so repeating events resolve to the selected occurrence.
        let predicate = eventStore.predicateForEvents(withStart: original.startDate, end: original.endDate, calendars: [calendar])
        guard let event = eventStore.events(matching: predicate).first(where: {
            ($0.eventIdentifier ?? $0.calendarItemIdentifier) == original.eventIdentifier && $0.startDate == original.startDate
        }), event.endDate == original.endDate, (event.title?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Untitled Event") == original.title else { throw CalendarSyncError.eventChanged }
        let previousStart = event.startDate
        let previousEnd = event.endDate
        event.startDate = start
        event.endDate = end
        do { try eventStore.save(event, span: .thisEvent, commit: true) }
        catch {
            event.startDate = previousStart
            event.endDate = previousEnd
            throw error
        }
    }

    func scheduleAllDay(_ original: NightLoopCalendarEvent, start: Date, end: Date, in context: ModelContext) throws {
        let policy = CalendarEditingPolicy(storedValue: UserDefaults.standard.string(forKey: CalendarEditingPolicy.storageKey) ?? "")
        try Self.validateAllDayScheduling(original, start: start, end: end, policy: policy)
        let event = try editableEvent(original)
        let previousStart = event.startDate
        let previousEnd = event.endDate
        let previousTimeZone = event.timeZone
        event.isAllDay = false
        event.timeZone = .autoupdatingCurrent
        event.startDate = start
        event.endDate = end
        do { try eventStore.save(event, span: .thisEvent) }
        catch {
            event.isAllDay = true
            event.timeZone = previousTimeZone
            event.startDate = previousStart
            event.endDate = previousEnd
            throw error
        }
        do {
            let id = NightLoopCalendarEvent.identity(calendarID: event.calendar.calendarIdentifier,
                eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier, start: event.startDate)
            try CalendarEventCompletionStore.moveCompletion(from: original.id, to: id, in: context)
        } catch {
            event.isAllDay = true
            event.timeZone = previousTimeZone
            event.startDate = previousStart
            event.endDate = previousEnd
            try eventStore.save(event, span: .thisEvent)
            throw error
        }
    }

    static func validateAllDayScheduling(_ event: NightLoopCalendarEvent, start: Date, end: Date, policy: CalendarEditingPolicy) throws {
        guard policy.allowsEditing(event.calendarID, writable: event.isWritable) else { throw CalendarSyncError.editingLocked }
        guard event.isAllDay, start.timeIntervalSinceReferenceDate.isFinite, end.timeIntervalSinceReferenceDate.isFinite,
              end > start else { throw CalendarSyncError.invalidDates }
    }

    func update(_ original: NightLoopCalendarEvent, title: String, start: Date, end: Date, scope: ScheduledTaskEditScope, isAllDay: Bool? = nil, in context: ModelContext? = nil) throws {
        let event = try editableEvent(original)
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw ScheduledTaskError.emptyTitle }
        guard start.timeIntervalSinceReferenceDate.isFinite, end.timeIntervalSinceReferenceDate.isFinite,
              end > start else { throw CalendarSyncError.invalidDates }
        let previousAllDay = event.isAllDay
        let previousTimeZone = event.timeZone
        let previousTitle = event.title
        let previousStart = event.startDate
        let previousEnd = event.endDate
        let allDay = isAllDay ?? original.isAllDay
        let range = allDay ? try Self.allDayRange(start: start, end: end) : DateInterval(start: start, end: end)
        event.title = title
        event.isAllDay = allDay
        if allDay != previousAllDay { event.timeZone = allDay ? nil : .autoupdatingCurrent }
        event.startDate = range.start
        event.endDate = range.end
        do {
            try eventStore.save(event, span: scope == .future ? .futureEvents : .thisEvent)
            if let context {
                let id = NightLoopCalendarEvent.identity(calendarID: event.calendar.calendarIdentifier,
                    eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier, start: event.startDate)
                do { try CalendarEventCompletionStore.moveCompletion(from: original.id, to: id, in: context) }
                catch {
                    event.title = previousTitle
                    event.isAllDay = previousAllDay
                    event.timeZone = previousTimeZone
                    event.startDate = previousStart
                    event.endDate = previousEnd
                    try eventStore.save(event, span: scope == .future ? .futureEvents : .thisEvent)
                    throw error
                }
            }
        }
        catch {
            event.isAllDay = previousAllDay
            event.timeZone = previousTimeZone
            event.title = previousTitle
            event.startDate = previousStart
            event.endDate = previousEnd
            throw error
        }
    }

    static func allDayRange(start: Date, end: Date, calendar: Calendar = .autoupdatingCurrent) throws -> DateInterval {
        guard start.timeIntervalSinceReferenceDate.isFinite, end.timeIntervalSinceReferenceDate.isFinite, end > start else {
            throw CalendarSyncError.invalidDates
        }
        let firstDay = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        guard let exclusiveEnd = end == endDay ? endDay : calendar.date(byAdding: .day, value: 1, to: endDay),
              exclusiveEnd > firstDay else { throw CalendarSyncError.invalidDates }
        return DateInterval(start: firstDay, end: exclusiveEnd)
    }

    func delete(_ original: NightLoopCalendarEvent, scope: ScheduledTaskEditScope) throws {
        let event = try editableEvent(original)
        try eventStore.remove(event, span: scope == .future ? .futureEvents : .thisEvent)
    }

    func deleteOccurrences(_ originals: [NightLoopCalendarEvent], updatingLocal: () throws -> Void) throws {
        let events = try originals.map(editableEvent)
        do {
            for event in events { try eventStore.remove(event, span: .thisEvent, commit: false) }
            try eventStore.commit()
        } catch {
            eventStore.reset()
            throw error
        }
        do { try updatingLocal() }
        catch {
            for event in events { try eventStore.save(event, span: .thisEvent, commit: false) }
            try eventStore.commit()
            throw error
        }
    }

    private func editableEvent(_ original: NightLoopCalendarEvent) throws -> EKEvent {
        guard permissionState == .fullAccess else { throw CalendarSyncError.accessUnavailable }
        let policy = CalendarEditingPolicy(storedValue: UserDefaults.standard.string(forKey: CalendarEditingPolicy.storageKey) ?? "")
        guard policy.allowsEditing(original.calendarID, writable: original.isWritable),
              let calendar = availableCalendars().first(where: { $0.calendarIdentifier == original.calendarID }),
              calendar.allowsContentModifications else { throw CalendarSyncError.editingLocked }
        let predicate = eventStore.predicateForEvents(withStart: original.startDate, end: original.endDate, calendars: [calendar])
        guard let event = eventStore.events(matching: predicate).first(where: {
            ($0.eventIdentifier ?? $0.calendarItemIdentifier) == original.eventIdentifier && $0.startDate == original.startDate
        }), event.endDate == original.endDate,
           (event.title?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Untitled Event") == original.title else {
            throw CalendarSyncError.eventChanged
        }
        return event
    }

    static func validateEdit(_ event: NightLoopCalendarEvent, start: Date, end: Date, policy: CalendarEditingPolicy) throws {
        guard policy.allowsEditing(event.calendarID, writable: event.isWritable) else { throw CalendarSyncError.editingLocked }
        guard start.timeIntervalSinceReferenceDate.isFinite, end.timeIntervalSinceReferenceDate.isFinite, end > start,
              !event.isAllDay else { throw CalendarSyncError.invalidDates }
    }

    func fetchEvents(
        on date: Date = .now,
        calendar: Calendar = .autoupdatingCurrent,
        selection: CalendarSelection = CalendarSelection(),
        entireWeek: Bool = false
    ) throws -> [NightLoopCalendarEvent] {
        refreshAccess()
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            throw CalendarSyncError.accessUnavailable
        }
        guard let range = entireWeek ? calendar.weekRange(containing: date) : calendar.dayRange(containing: date) else {
            throw CalendarSyncError.invalidDayRange
        }

        let calendars = eventStore.calendars(for: .event).filter { selection.contains($0.calendarIdentifier) }
        // EventKit may treat an empty calendars array as all calendars.
        guard !calendars.isEmpty else { return [] }
        let predicate = eventStore.predicateForEvents(
            withStart: range.lowerBound,
            end: range.upperBound,
            calendars: calendars
        )

        let events = eventStore.events(matching: predicate).compactMap { event -> NightLoopCalendarEvent? in
            guard let eventCalendar = event.calendar, let start = event.startDate, let end = event.endDate, end > start else { return nil }
            let isDeclined = event.attendees?.contains {
                $0.isCurrentUser && $0.participantStatus == .declined
            } ?? false
            guard CalendarEventVisibility.shouldInclude(
                isCanceled: event.status == .canceled,
                isDeclinedByCurrentUser: isDeclined
            ) else { return nil }

            let color = NSColor(cgColor: eventCalendar.cgColor)?.usingColorSpace(.sRGB)
            let stableID = NightLoopCalendarEvent.identity(calendarID: eventCalendar.calendarIdentifier,
                eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier, start: start)
            let mapped = NightLoopCalendarEvent(
                id: stableID,
                title: event.title?.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty ?? "Untitled Event",
                startDate: start,
                endDate: end,
                isAllDay: event.isAllDay,
                calendarTitle: eventCalendar.title,
                calendarColor: CalendarColorComponents(
                    red: Double(color?.redComponent ?? 0.55),
                    green: Double(color?.greenComponent ?? 0.28),
                    blue: Double(color?.blueComponent ?? 0.25),
                    alpha: Double(color?.alphaComponent ?? 1)
                ),
                calendarID: eventCalendar.calendarIdentifier,
                eventIdentifier: event.eventIdentifier ?? event.calendarItemIdentifier,
                isWritable: eventCalendar.allowsContentModifications,
                taskIcon: TimelineCalendarTask.icon(from: event.url),
                isRecurring: event.hasRecurrenceRules
            )
            return mapped.overlaps(range) ? mapped : nil
        }
        return CalendarEventOrdering.sort(events)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
