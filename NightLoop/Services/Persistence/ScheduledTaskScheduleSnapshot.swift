import Foundation

struct ScheduledTaskScheduleSnapshot: Equatable {
    let id: UUID
    let taskID: UUID
    let effectiveDay: Date
    let endsBefore: Date?
    let draft: ScheduledTaskDraft
    let hour: Int
    let minute: Int

    init(_ schedule: ScheduledTaskSchedule) {
        id = schedule.id
        taskID = schedule.taskID
        effectiveDay = schedule.effectiveDay
        endsBefore = schedule.endsBefore
        var draft = ScheduledTaskDraft(startingAt: schedule.startDate, durationMinutes: schedule.durationMinutes)
        draft.title = schedule.title
        draft.iconName = schedule.iconName
        draft.repeatWeekdaysMask = schedule.weekdaysMask
        self.draft = draft
        hour = schedule.hour
        minute = schedule.minute
    }

    func restored() -> ScheduledTaskSchedule {
        let schedule = ScheduledTaskSchedule(taskID: taskID, draft: draft, effectiveDay: effectiveDay, id: id)
        schedule.endsBefore = endsBefore
        schedule.hour = hour
        schedule.minute = minute
        return schedule
    }
}
