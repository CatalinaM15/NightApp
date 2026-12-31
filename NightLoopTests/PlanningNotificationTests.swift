import Foundation
import Testing
@testable import NightLoop

@MainActor
@Suite("Planning notifications")
struct PlanningNotificationTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        return calendar
    }

    private func date(_ day: Int, hour: Int = 8) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test func overdueThresholdAndDailyLimit() {
        #expect(!PlanningNotificationPlan.shouldAlertOverdue(count: 3, lastAlert: nil, now: date(5), calendar: calendar))
        #expect(PlanningNotificationPlan.shouldAlertOverdue(count: 4, lastAlert: nil, now: date(5), calendar: calendar))
        #expect(!PlanningNotificationPlan.shouldAlertOverdue(count: 8, lastAlert: date(5), now: date(5, hour: 20), calendar: calendar))
        #expect(PlanningNotificationPlan.shouldAlertOverdue(count: 4, lastAlert: date(5), now: date(6), calendar: calendar))
    }

    @Test func timelineExcludesCompletedTasksAndWaitsUntilTaskEndsForOverdue() {
        let past = ScheduledTask(title: "Overdue", iconName: "checklist", startDate: date(5, hour: 1), durationMinutes: 30)
        let current = ScheduledTask(title: "Current", iconName: "checklist", startDate: date(5), durationMinutes: 60)
        let next = ScheduledTask(title: "Next", iconName: "checklist", startDate: date(5, hour: 9), durationMinutes: 30)
        let done = ScheduledTask(title: "Done", iconName: "checklist", startDate: date(6), durationMinutes: 30)
        done.completedAt = date(5)
        let plan = PlanningNotificationPlan.timeline(tasks: [past, current, next, done], schedules: [], records: [],
            now: date(5).addingTimeInterval(1800), calendar: calendar)
        #expect(plan.overdue.map(\.task.id) == [past.id])
        #expect(plan.alerts.count == 1)
        #expect(plan.alerts.first?.title == "Time for Next")
        #expect(plan.alerts.first?.timelineDate == next.startDate)
    }

    @Test func overdueIgnoresEarlierDays() {
        let yesterday = ScheduledTask(title: "Yesterday", iconName: "checklist", startDate: date(4), durationMinutes: 30)
        let today = ScheduledTask(title: "Today", iconName: "checklist", startDate: date(5, hour: 7), durationMinutes: 30)
        let plan = PlanningNotificationPlan.timeline(tasks: [yesterday, today], schedules: [], records: [],
            now: date(5, hour: 12), calendar: calendar)
        #expect(plan.overdue.map(\.task.id) == [today.id])
    }

    @Test func recurringAlertsRespectCompletionSkipAndRescheduling() {
        let task = ScheduledTask(title: "Repeat", iconName: "checklist", startDate: date(5, hour: 10), durationMinutes: 30)
        var draft = ScheduledTaskDraft(task: task)
        draft.repeatWeekdaysMask = RoutineSchedule.allDaysMask
        let schedule = ScheduledTaskSchedule(taskID: task.id, draft: draft, effectiveDay: date(5), calendar: calendar)
        let completed = ScheduledTaskOccurrenceRecord(taskID: task.id, dayKey: CivilDay(date: date(5), calendar: calendar).key)
        completed.completedAt = date(5)
        let skipped = ScheduledTaskOccurrenceRecord(taskID: task.id, dayKey: CivilDay(date: date(6), calendar: calendar).key)
        skipped.isSkipped = true
        let moved = ScheduledTaskOccurrenceRecord(taskID: task.id, dayKey: CivilDay(date: date(7), calendar: calendar).key)
        moved.overrideStart = date(7, hour: 12)
        moved.overrideTitle = "Moved"
        moved.overrideDuration = 60
        let plan = PlanningNotificationPlan.timeline(tasks: [task], schedules: [schedule], records: [completed, skipped, moved], now: date(5), calendar: calendar)
        #expect(plan.overdue.isEmpty)
        #expect(plan.alerts.first?.title == "Time for Moved")
        #expect(plan.alerts.first?.date == date(7, hour: 12))
        #expect(Set(plan.alerts.map(\.id)).count == plan.alerts.count)
    }

    @Test func saturdaySummaryIncludesOnlyEligibleItemsAndSkipsEmptySummaries() {
        func item(_ title: String, kind: MaintenanceKind, frequency: MaintenanceFrequency, last: Date?) -> MaintenanceItem {
            let item = MaintenanceItem(title: title, kind: kind, frequency: frequency)
            if let last { item.records = [MaintenanceRecord(date: last, item: item)] }
            return item
        }
        let old = calendar.date(byAdding: .month, value: -1, to: date(4))!
        let items = [
            item("Dentist", kind: .doctorVisits, frequency: .monthly, last: old),
            item("Haircut", kind: .personalMaintenance, frequency: .monthly, last: old),
            item("Filter", kind: .personalMaintenance, frequency: .monthly, last: old),
            item("Weekly", kind: .chores, frequency: .weekly, last: old),
            item("Archived chore", kind: .chores, frequency: .monthly, last: old),
            item("No history", kind: .personalMaintenance, frequency: .monthly, last: nil),
            item("Not yet", kind: .personalMaintenance, frequency: .yearly, last: date(1))
        ]
        let alerts = PlanningNotificationPlan.maintenance(items: items, now: date(5), calendar: calendar)
        let first = alerts.first!
        #expect(first.date == date(5, hour: 9))
        #expect(alerts.count == 4)
        #expect(first.body.contains("Dentist") && first.body.contains("Haircut") && first.body.contains("Filter"))
        #expect(!first.body.contains("Weekly") && !first.body.contains("No history") && !first.body.contains("Not yet"))
        #expect(PlanningNotificationPlan.maintenance(items: [], now: date(5), calendar: calendar).isEmpty)
        let next = PlanningNotificationPlan.maintenance(items: items, now: date(5, hour: 10), calendar: calendar)
        #expect(next.first?.date == date(12, hour: 9))
    }
}
