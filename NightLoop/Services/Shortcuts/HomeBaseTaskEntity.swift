import AppIntents

struct HomeBaseTaskEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "HomeBase Task"
    static var defaultQuery = HomeBaseTaskQuery()
    let id: String
    @Property(title: "Calendar") var calendarName: String?
    @Property(title: "Title") var title: String
    @Property(title: "Date") var date: Date
    @Property(title: "Duration in Minutes") var duration: Int
    @Property(title: "All Day") var allDay: Bool
    @Property(title: "Completed") var completed: Bool

    var displayRepresentation: DisplayRepresentation {
        let timing = date.formatted(date: .abbreviated, time: allDay ? .omitted : .shortened)
        return DisplayRepresentation(title: "\(title)", subtitle: "\(timing)\(calendarName.map { " · " + $0 } ?? "")")
    }

    init(_ event: NightLoopCalendarEvent, completed: Bool = false) {
        id = "event:\(event.startDate.timeIntervalSinceReferenceDate):\(event.id)"
        title = event.title
        date = event.startDate
        duration = Int(event.endDate.timeIntervalSince(event.startDate) / 60)
        allDay = event.isAllDay
        self.completed = completed
        calendarName = event.calendarTitle
    }

    init(_ task: AllDayTask) {
        id = "all-day:\(task.id.uuidString)"
        title = task.title; date = task.date; duration = 0; allDay = true; completed = false
        calendarName = nil
    }

    init(_ task: ScheduledTaskOccurrence) {
        id = task.isRecurring ? task.id : "task:\(task.task.id.uuidString)"
        title = task.draft.title; date = task.draft.startDate; duration = task.draft.durationMinutes
        allDay = false; completed = task.isCompleted
        calendarName = nil
    }
}
