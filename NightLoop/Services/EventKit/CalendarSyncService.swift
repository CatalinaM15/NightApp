import AppKit
import EventKit
import Foundation

enum CalendarSyncError: LocalizedError {
    case accessUnavailable
    case invalidDayRange

    var errorDescription: String? {
        switch self {
        case .accessUnavailable: "Calendar access is unavailable."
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

    init(eventStore: EKEventStore) {
        self.eventStore = eventStore
    }

    func availableCalendars() -> [EKCalendar] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        return eventStore.calendars(for: .event).sorted {
            ($0.source.title, $0.title) < ($1.source.title, $1.title)
        }
    }

    func fetchEvents(
        on date: Date = .now,
        calendar: Calendar = .autoupdatingCurrent,
        selection: CalendarSelection = CalendarSelection(),
        entireWeek: Bool = false
    ) throws -> [NightLoopCalendarEvent] {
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
            let stableID = "calendar-\(eventCalendar.calendarIdentifier)-\(event.eventIdentifier ?? event.calendarItemIdentifier)-\(start.timeIntervalSinceReferenceDate)"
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
                )
            )
            return mapped.overlaps(range) ? mapped : nil
        }
        return CalendarEventOrdering.sort(events)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
