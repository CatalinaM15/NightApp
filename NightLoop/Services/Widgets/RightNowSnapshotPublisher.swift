import EventKit
import SwiftData
import WidgetKit

@MainActor
enum RightNowSnapshotPublisher {
    static func publish(context: ModelContext, calendarSource: CalendarSyncService, selection: CalendarSelection,
                        now: Date = .now, calendar: Calendar = .autoupdatingCurrent, forceReload: Bool = false) throws {
        if !ModelContainerFactory.isTesting {
            try DailyTapQueue.drain(DailyTapQueue.directory()) { tap in
                try DailyWidgetState(context: context, date: tap.date)?.tap(tap.kind, at: tap.date)
            }
        }
        let tasks = try context.fetch(FetchDescriptor<ScheduledTask>())
        let schedules = try context.fetch(FetchDescriptor<ScheduledTaskSchedule>())
        let records = try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>())
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 7, to: start) else { return }
        var activities: [String: RightNowActivity] = [:]
        let calendarAvailable = calendarSource.permissionState == .fullAccess
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            for occurrence in ScheduledTaskRecurrence.occurrences(tasks: tasks, schedules: schedules, records: records, on: day, calendar: calendar)
            where !occurrence.isCompleted {
                let draft = occurrence.draft
                activities[occurrence.id] = RightNowActivity(id: occurrence.id, title: draft.title, iconName: draft.iconName,
                    startDate: draft.startDate, endDate: draft.startDate.addingTimeInterval(Double(draft.durationMinutes) * 60))
            }
            if calendarAvailable {
                for event in try calendarSource.fetchEvents(on: day, calendar: calendar, selection: selection) where !event.isAllDay {
                    activities[event.id] = RightNowActivity(id: event.id, title: event.title, iconName: "calendar",
                        startDate: event.startDate, endDate: event.endDate)
                }
            }
        }
        var snapshot = RightNowSnapshot(version: 1, updatedAt: now, validUntil: end,
            timeZoneIdentifier: calendar.timeZone.identifier, calendarAvailable: calendarAvailable,
            activities: activities.values.sorted { $0.id < $1.id })
        snapshot.careItems = try context.fetch(FetchDescriptor<MaintenanceItem>()).compactMap { item in
            guard item.frequency != MaintenanceFrequency.weekly.rawValue,
                  let kind = MaintenanceKind.visible(item.kind), let days = item.daysUntilDue(on: now, calendar: calendar),
                  let due = calendar.date(byAdding: .day, value: days, to: start) else { return nil }
            return WidgetCareItem(id: item.id, title: item.title, kind: item.kind, iconName: kind.iconName, dueDate: due)
        }.sorted { $0.id.uuidString < $1.id.uuidString }
        let history = try context.fetch(FetchDescriptor<SlotSelectionHistory>())
        snapshot.cards = RotatingCardCategory.allCases.map { category in
            let selected = history.first { $0.category == category.rawValue && calendar.isDate($0.date, inSameDayAs: now) }
            return WidgetCard(id: category.rawValue, title: selected?.optionName ?? "Set up", iconName: category.iconName,
                completed: selected?.completedAt == nil ? 0 : 1, total: selected == nil ? 0 : 1, selectionID: selected?.id)
        }
        let routines = try context.fetch(FetchDescriptor<Routine>())
        for slot in 5...7 {
            guard let routine = TodayCardsStore.routine(forSlot: slot, in: routines), routine.isActive else {
                snapshot.cards?.append(WidgetCard(id: "empty-\(slot)", title: "Experiment \(slot - 4)", iconName: "plus", completed: 0, total: 0, selectionID: nil))
                continue
            }
            snapshot.cards?.append(WidgetCard(id: routine.id.uuidString, title: routine.title, iconName: routine.iconName,
                completed: RoutineGroupCompletionStore.completedStepCount(for: routine, on: now, calendar: calendar),
                total: routine.steps.count, selectionID: nil))
        }
        snapshot.cardsDate = start
        snapshot.allDayTasks = try context.fetch(FetchDescriptor<AllDayTask>()).filter { $0.date >= start && $0.date < end }
            .sorted { ($0.date, $0.title) < ($1.date, $1.title) }.compactMap {
                guard let next = calendar.date(byAdding: .day, value: 1, to: $0.date) else { return nil }
                return RightNowActivity(id: $0.id.uuidString, title: $0.title, iconName: $0.iconName, startDate: $0.date, endDate: next)
            }
        snapshot.daily = try DailyWidgetState(context: context, date: now)?.items()
        snapshot.dailyDate = start
        let changed = try RightNowSnapshotStore.write(snapshot, to: RightNowSnapshotStore.fileURL())
        // An unchanged snapshot can still need a reload after an extension update or host failure.
        if changed || forceReload {
            WidgetCenter.shared.reloadTimelines(ofKind: RightNowSnapshotStore.widgetKind)
            WidgetCenter.shared.reloadTimelines(ofKind: "HomeBase.DayTimeline")
            WidgetCenter.shared.reloadTimelines(ofKind: "HomeBase.ComingDue")
            WidgetCenter.shared.reloadTimelines(ofKind: "HomeBase.TodaysCards")
            WidgetCenter.shared.reloadTimelines(ofKind: "HomeBase.Daily")
        }
    }
}
