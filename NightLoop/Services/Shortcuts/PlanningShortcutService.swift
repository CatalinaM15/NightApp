import EventKit
import Foundation
import SwiftData
import WidgetKit

@MainActor
enum PlanningShortcutService {
    static func runningLateStart(time: Date?, now: Date = .now, calendar: Calendar = .autoupdatingCurrent) throws -> Date {
        guard let time else { return now }
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        guard let start = calendar.date(bySettingHour: clock.hour ?? 0, minute: clock.minute ?? 0, second: 0, of: now) else {
            throw ScheduledTaskError.invalidDate
        }
        return start
    }

    static func closeDayTasks(on day: Date, now: Date = .now, events: [NightLoopCalendarEvent] = [], in context: ModelContext) throws -> [HomeBaseTaskEntity] {
        let local = try occurrences(on: day, in: context).filter {
            let running = $0.draft.startDate <= now && $0.draft.startDate.addingTimeInterval(Double($0.draft.durationMinutes) * 60) > now
            return !$0.isCompleted && !running && DayMarker(title: $0.draft.title) == nil
        }.map(HomeBaseTaskEntity.init)
        let completed = Set(try context.fetch(FetchDescriptor<CalendarEventCompletion>()).map(\.eventID))
        guard let range = Calendar.autoupdatingCurrent.dayRange(containing: day) else { throw ScheduledTaskError.invalidDate }
        let calendar = events.filter {
            $0.overlaps(range) && !completed.contains($0.id) && ($0.isAllDay || !($0.startDate <= now && $0.endDate > now))
        }.map { HomeBaseTaskEntity($0) }
        return (local + calendar).sorted { $0.date == $1.date ? $0.title < $1.title : $0.date < $1.date }
    }

    static func completeCloseDayTasks(ids: [String], on day: Date, now: Date = .now,
                                     events: [NightLoopCalendarEvent] = [], in context: ModelContext) throws {
        let eligible = Set(try closeDayTasks(on: day, now: now, events: events, in: context).map(\.id))
        guard Set(ids).count == ids.count, Set(ids).isSubset(of: eligible) else { throw ScheduledTaskError.scheduleChanged }
        let calendar = events.filter { ids.contains(HomeBaseTaskEntity($0).id) }
        let calendarIDs = Set(calendar.map { HomeBaseTaskEntity($0).id })
        let local = try ids.filter { !calendarIDs.contains($0) }.map { id -> ScheduledTaskOccurrence in
            guard let task = try occurrence(id: id, in: context) else { throw ScheduledTaskError.scheduleChanged }
            return task
        }
        try context.transaction {
            for task in local { try ScheduledTaskRecurrenceStore.stageCompletion(true, for: task, in: context) }
            for event in calendar { try CalendarEventCompletionStore.stageCompleted(true, eventID: event.id, at: now, in: context) }
            try context.save()
        }
    }

    static func deletableCloseDayTasks(_ tasks: [HomeBaseTaskEntity], events: [NightLoopCalendarEvent], policy: CalendarEditingPolicy) -> [HomeBaseTaskEntity] {
        tasks.filter { task in
            guard let event = events.first(where: { HomeBaseTaskEntity($0).id == task.id }) else { return task.calendarName == nil }
            return policy.allowsEditing(event.calendarID, writable: event.isWritable)
        }
    }

    static func deleteUnfinished(ids: [String], on day: Date, now: Date = .now,
                                 events: [NightLoopCalendarEvent] = [], in context: ModelContext) throws {
        let eligible = Set(try closeDayTasks(on: day, now: now, events: events, in: context).map(\.id))
        guard Set(ids).count == ids.count, Set(ids).isSubset(of: eligible) else { throw ScheduledTaskError.scheduleChanged }
        let calendar = events.filter { ids.contains(HomeBaseTaskEntity($0).id) }
        let calendarIDs = Set(calendar.map { HomeBaseTaskEntity($0).id })
        let selected = try ids.filter { !calendarIDs.contains($0) }.map { id -> ScheduledTaskOccurrence in
            guard let occurrence = try occurrence(id: id, in: context) else { throw ScheduledTaskError.scheduleChanged }
            return occurrence
        }
        let removeLocal = {
            try context.transaction {
                for occurrence in selected { try ScheduledTaskRecurrenceStore.stageOccurrenceDeletion(occurrence, in: context) }
                try context.save()
            }
        }
        if calendar.isEmpty { try removeLocal() }
        else { try CalendarSyncService(eventStore: EKEventStore()).deleteOccurrences(calendar, updatingLocal: removeLocal) }
    }

    static func occurrences(on date: Date, in context: ModelContext) throws -> [ScheduledTaskOccurrence] {
        ScheduledTaskRecurrence.occurrences(tasks: try context.fetch(FetchDescriptor<ScheduledTask>()),
            schedules: try context.fetch(FetchDescriptor<ScheduledTaskSchedule>()),
            records: try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()), on: date)
    }

    static func tasks(on date: Date, in context: ModelContext) throws -> [HomeBaseTaskEntity] {
        let calendar = Calendar.autoupdatingCurrent
        let allDay = try context.fetch(FetchDescriptor<AllDayTask>()).filter { calendar.isDate($0.date, inSameDayAs: date) }
        return allDay.sorted { $0.title < $1.title }.map(HomeBaseTaskEntity.init) + (try occurrences(on: date, in: context)).map(HomeBaseTaskEntity.init)
    }

    static func occurrence(id: String, in context: ModelContext) throws -> ScheduledTaskOccurrence? {
        if id.hasPrefix("task:"), let taskID = UUID(uuidString: String(id.dropFirst(5))),
           let task = try context.fetch(FetchDescriptor<ScheduledTask>()).first(where: { $0.id == taskID }) {
            return try occurrences(on: task.startDate, in: context).first { $0.task.id == taskID && !$0.isRecurring }
        }
        guard id.count == 47, let taskID = UUID(uuidString: String(id.prefix(36))) else { return nil }
        guard let origin = try? ScheduledTaskTimeInput.parse(date: String(id.suffix(10)), time: "12:00") else { return nil }
        let records = try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>())
        let record = records.first { $0.key == id }
        let tasks = try context.fetch(FetchDescriptor<ScheduledTask>()).filter { $0.id == taskID }
        let date = record?.overrideStart ?? tasks.first.flatMap { Calendar.current.isDate($0.startDate, inSameDayAs: origin) ? $0.startDate : nil } ?? origin
        return try occurrences(on: date, in: context).first { $0.id == id }
    }

    static func entity(id: String, in context: ModelContext) throws -> HomeBaseTaskEntity? {
        if id.hasPrefix("event:") {
            let parts = id.split(separator: ":", maxSplits: 2)
            guard parts.count == 3, let time = Double(parts[1]), time.isFinite else { return nil }
            let date = Date(timeIntervalSinceReferenceDate: time)
            guard date >= .distantPast, date <= .distantFuture else { return nil }
            let events = try calendarEvents(on: date, includeCalendar: true)
            let done = Set(try context.fetch(FetchDescriptor<CalendarEventCompletion>()).map(\.eventID))
            return events.first { HomeBaseTaskEntity($0).id == id }.map { HomeBaseTaskEntity($0, completed: done.contains($0.id)) }
        }
        if id.hasPrefix("all-day:"), let uuid = UUID(uuidString: String(id.dropFirst(8))) {
            return try context.fetch(FetchDescriptor<AllDayTask>()).first { $0.id == uuid }.map(HomeBaseTaskEntity.init)
        }
        return try occurrence(id: id, in: context).map(HomeBaseTaskEntity.init)
    }

    static func calendarEvents(on date: Date, includeCalendar: Bool) throws -> [NightLoopCalendarEvent] {
        guard includeCalendar else { return [] }
        let service = CalendarSyncService(eventStore: EKEventStore())
        let selection = CalendarSelection(storedValue: UserDefaults.standard.string(forKey: "timelineCalendarSelection") ?? "")
        return try service.fetchEvents(on: date, selection: selection)
    }

    static func eventsForMove(tasks: [HomeBaseTaskEntity], to destination: Date, includeCalendar: Bool, in context: ModelContext) throws -> [NightLoopCalendarEvent] {
        guard includeCalendar else { return [] }
        let tasks = try tasks.map { task -> HomeBaseTaskEntity in
            guard let current = try entity(id: task.id, in: context) else { throw ScheduledTaskError.scheduleChanged }
            return current
        }
        guard let first = tasks.filter({ !$0.allDay }).map(\.date).min() else { return [] }
        let shift = destination.timeIntervalSince(first)
        let calendar = Calendar.autoupdatingCurrent
        var days: Set<Date> = []
        for task in tasks where !task.allDay {
            let start = task.date.addingTimeInterval(shift)
            let end = start.addingTimeInterval(Double(task.duration) * 60)
            days.insert(calendar.startOfDay(for: start))
            days.insert(calendar.startOfDay(for: end))
        }
        return try days.flatMap { try calendarEvents(on: $0, includeCalendar: true) }
    }

    static func freeWindows(on date: Date, startHour: Int, endHour: Int, minimumMinutes: Int,
                            events: [NightLoopCalendarEvent], after: Date? = nil, in context: ModelContext) throws -> [HomeBaseFreeWindow] {
        guard (0...23).contains(startHour), (1...24).contains(endHour), startHour < endHour,
              (1...1440).contains(minimumMinutes) else { throw ScheduledTaskError.invalidDuration }
        let calendar = Calendar.autoupdatingCurrent
        let start = max(calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: date)!, after ?? .distantPast)
        let end = endHour == 24 ? calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
            : calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: date)!
        let items = DayTimelineItem.occurrences(try occurrences(on: date, in: context).filter { !$0.isCompleted }) + DayTimelineItem.appointments(events)
        return DayTimelineLayout.segments(for: items, on: date).compactMap { segment in
            let low = max(start, segment.startDate), high = min(end, segment.endDate)
            guard segment.item == nil, high.timeIntervalSince(low) >= Double(minimumMinutes) * 60 else { return nil }
            return HomeBaseFreeWindow(start: low, end: high)
        }
    }

    static func summary(on date: Date, in context: ModelContext) throws -> String {
        let all = try tasks(on: date, in: context)
        let timed = all.filter { !$0.allDay }
        guard let day = Calendar.autoupdatingCurrent.dateInterval(of: .day, for: date) else { throw ScheduledTaskError.invalidDate }
        let seconds = timed.reduce(0.0) { sum, task in
            sum + max(0, min(day.end, task.date.addingTimeInterval(Double(task.duration) * 60)).timeIntervalSince(max(day.start, task.date)))
        }
        return "\(date.formatted(date: .abbreviated, time: .omitted)): \(all.filter(\.allDay).count) all-day, \(timed.count) timed tasks, \(timed.filter(\.completed).count) completed, \(Int(seconds / 60)) planned minutes."
    }

    static func complete(ids: [String], completed: Bool, in context: ModelContext) throws {
        let occurrences = try ids.map { id -> ScheduledTaskOccurrence in
            guard let task = try occurrence(id: id, in: context) else { throw ScheduledTaskError.scheduleChanged }
            return task
        }
        try context.transaction {
            for occurrence in occurrences { try ScheduledTaskRecurrenceStore.stageCompletion(completed, for: occurrence, in: context) }
            try context.save()
        }
    }

    static func move(ids: [String], to destination: Date, events: [NightLoopCalendarEvent], in context: ModelContext) throws {
        let selected = try ids.map { id -> HomeBaseTaskEntity in
            guard let value = try entity(id: id, in: context) else { throw ScheduledTaskError.scheduleChanged }
            return value
        }
        guard Set(ids).count == ids.count, let first = selected.filter({ !$0.allDay }).map(\.date).min() ?? selected.first?.date,
              destination.timeIntervalSinceReferenceDate.isFinite, destination >= .distantPast, destination <= .distantFuture else {
            throw ScheduledTaskError.invalidDate
        }
        let shift = destination.timeIntervalSince(first)
        let moved = selected.map { ($0, $0.date.addingTimeInterval(shift)) }
        let allDay = try context.fetch(FetchDescriptor<AllDayTask>())
        let scheduled = try selected.filter { !$0.allDay }.map { entity -> ScheduledTaskOccurrence in
            guard let value = try occurrence(id: entity.id, in: context) else { throw ScheduledTaskError.scheduleChanged }
            return value
        }
        for (entity, start) in moved where !entity.allDay {
            guard let occurrence = scheduled.first(where: { HomeBaseTaskEntity($0).id == entity.id }) else { throw ScheduledTaskError.scheduleChanged }
            var draft = occurrence.draft; draft.startDate = start; _ = try draft.validated()
            let end = start.addingTimeInterval(Double(entity.duration) * 60)
            let other = try (occurrences(on: start, in: context) + occurrences(on: end, in: context)).filter { !$0.isCompleted && !ids.contains(HomeBaseTaskEntity($0).id) }
            if DayTimelineItem.occurrences(other).contains(where: { $0.startDate < end && $0.endDate > start }) ||
                events.contains(where: { !$0.isAllDay && $0.startDate < end && $0.endDate > start }) {
                throw CocoaError(.validationMultipleErrors, userInfo: [NSLocalizedDescriptionKey: "The proposed move overlaps another activity. Choose another time."])
            }
        }
        try context.transaction {
            for (entity, start) in moved {
                if entity.allDay {
                    guard let task = allDay.first(where: { "all-day:\($0.id.uuidString)" == entity.id }) else { throw ScheduledTaskError.scheduleChanged }
                    task.date = Calendar.autoupdatingCurrent.startOfDay(for: start)
                } else if let occurrence = scheduled.first(where: { HomeBaseTaskEntity($0).id == entity.id }) {
                    try ScheduledTaskRecurrenceStore.stageReschedule(occurrence, to: start, in: context)
                }
            }
            try context.save()
        }
    }

    static func refreshWidgets(in context: ModelContext) {
        let source = CalendarSyncService(eventStore: EKEventStore())
        let selection = CalendarSelection(storedValue: UserDefaults.standard.string(forKey: "timelineCalendarSelection") ?? "")
        do { try RightNowSnapshotPublisher.publish(context: context, calendarSource: source, selection: selection, forceReload: true) }
        catch { UserDefaults.standard.set(error.localizedDescription, forKey: "rightNowWidgetSyncError") }
    }

    static func refreshOutputs(in context: ModelContext) async {
        refreshWidgets(in: context)
        do {
            let defaults = UserDefaults.standard
            let now = Date.now
            let timeline = PlanningNotificationPlan.timeline(tasks: try context.fetch(FetchDescriptor<ScheduledTask>()),
                schedules: try context.fetch(FetchDescriptor<ScheduledTaskSchedule>()),
                records: try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()), now: now)
            let starts = defaults.object(forKey: "timelineStartNotifications") as? Bool ?? true
            let overdue = defaults.object(forKey: "timelineOverdueNotifications") as? Bool ?? true
            let maintenance = defaults.object(forKey: "weeklyMaintenanceNotifications") as? Bool ?? true
            let care = maintenance ? PlanningNotificationPlan.maintenance(items: try context.fetch(FetchDescriptor<MaintenanceItem>()), now: now) : []
            try await PlanningNotificationScheduler.shared.synchronize(alerts: (starts ? timeline.alerts : []) + care,
                overdueCount: overdue ? timeline.overdue.count : 0, overdueDate: timeline.overdue.first?.draft.startDate, now: now)
            defaults.removeObject(forKey: "planningNotificationSyncError")
        } catch { UserDefaults.standard.set(error.localizedDescription, forKey: "planningNotificationSyncError") }
    }
}
