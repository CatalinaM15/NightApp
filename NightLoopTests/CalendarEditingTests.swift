import Foundation
import Testing
@testable import NightLoop

@MainActor
struct CalendarEditingTests {
    @Test func timedEventsBecomeWholeCalendarDaysAcrossDaylightSaving() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 9)))
        let end = try #require(calendar.date(byAdding: .hour, value: 1, to: start))
        let range = try CalendarSyncService.allDayRange(start: start, end: end, calendar: calendar)
        #expect(calendar.component(.hour, from: range.start) == 0)
        #expect(calendar.component(.day, from: range.end) == 9)
        #expect(range.duration == 23 * 3600)
        let midnightEnd = try CalendarSyncService.allDayRange(start: start, end: range.end, calendar: calendar)
        #expect(midnightEnd == range)
        let multiDayEnd = try #require(calendar.date(byAdding: .day, value: 2, to: end))
        let multiDay = try CalendarSyncService.allDayRange(start: start, end: multiDayEnd, calendar: calendar)
        #expect(calendar.dateComponents([.day], from: multiDay.start, to: multiDay.end).day == 3)
        #expect(throws: CalendarSyncError.self) {
            try CalendarSyncService.allDayRange(start: end, end: start, calendar: calendar)
        }
    }

    @Test func editingRequiresBothLocksAndWriteAccess() {
        var policy = CalendarEditingPolicy()
        #expect(!policy.allowsEditing("work", writable: true))
        policy.isLocked = false
        #expect(!policy.allowsEditing("work", writable: true))
        policy.unlockedCalendars.insert("work")
        #expect(policy.allowsEditing("work", writable: true))
        #expect(!policy.allowsEditing("home", writable: true))
        #expect(!policy.allowsEditing("work", writable: false))
        #expect(CalendarEditingPolicy(storedValue: policy.storedValue) == policy)
        policy.isLocked = true
        #expect(!policy.allowsEditing("work", writable: true))
        #expect(!CalendarEditingPolicy(storedValue: "invalid").allowsEditing("work", writable: true))
    }

    @Test func allDaySchedulingRequiresUnlockAndUsesThirtyMinutePreview() throws {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var event = NightLoopCalendarEvent(id: "all-day", title: "Visit", startDate: start,
            endDate: start.addingTimeInterval(86400), isAllDay: true, calendarTitle: "Personal",
            calendarColor: CalendarColorComponents(red: 0, green: 0, blue: 0, alpha: 1),
            calendarID: "personal", eventIdentifier: "event", isWritable: true)
        var policy = CalendarEditingPolicy()
        #expect(event.timelineDragDuration == 1800)
        #expect(throws: CalendarSyncError.self) {
            try CalendarSyncService.validateAllDayScheduling(event, start: start, end: start.addingTimeInterval(1800), policy: policy)
        }
        policy.isLocked = false
        policy.unlockedCalendars.insert("personal")
        try CalendarSyncService.validateAllDayScheduling(event, start: start, end: start.addingTimeInterval(1800), policy: policy)
        for end in [start, start.addingTimeInterval(-60), Date(timeIntervalSinceReferenceDate: .infinity)] {
            #expect(throws: CalendarSyncError.self) {
                try CalendarSyncService.validateAllDayScheduling(event, start: start, end: end, policy: policy)
            }
        }
        event.isWritable = false
        #expect(throws: CalendarSyncError.self) {
            try CalendarSyncService.validateAllDayScheduling(event, start: start, end: start.addingTimeInterval(1800), policy: policy)
        }
    }

    @Test func savesRejectLockedReadOnlyAndInvalidTimes() throws {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        var event = NightLoopCalendarEvent(id: "event", title: "Work", startDate: start,
            endDate: start.addingTimeInterval(3600), isAllDay: false, calendarTitle: "Work",
            calendarColor: CalendarColorComponents(red: 0, green: 0, blue: 0, alpha: 1),
            calendarID: "work", eventIdentifier: "event", isWritable: true)
        var policy = CalendarEditingPolicy()
        #expect(throws: CalendarSyncError.self) {
            try CalendarSyncService.validateEdit(event, start: start, end: event.endDate, policy: policy)
        }
        policy.isLocked = false
        policy.unlockedCalendars = ["work"]
        try CalendarSyncService.validateEdit(event, start: start, end: event.endDate, policy: policy)
        for end in [start, start.addingTimeInterval(-60), Date(timeIntervalSinceReferenceDate: .infinity)] {
            #expect(throws: CalendarSyncError.self) {
                try CalendarSyncService.validateEdit(event, start: start, end: end, policy: policy)
            }
        }
        event.isWritable = false
        #expect(throws: CalendarSyncError.self) {
            try CalendarSyncService.validateEdit(event, start: start, end: event.endDate, policy: policy)
        }
    }
}
