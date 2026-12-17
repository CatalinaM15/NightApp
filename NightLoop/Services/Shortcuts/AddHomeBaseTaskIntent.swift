import AppIntents

struct AddHomeBaseTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Add Task"
    static var description = IntentDescription("Add a timed or all-day task to HomeBase without opening an editor.")
    @Parameter(title: "Title") var taskTitle: String
    @Parameter(title: "Date and Time") var date: Date
    @Parameter(title: "All Day", default: false) var allDay: Bool
    @Parameter(title: "Duration in Minutes", default: 30) var minutes: Int

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<HomeBaseTaskEntity> {
        let container = try ModelContainerFactory.automationContainer()
        let context = container.mainContext
        let result: HomeBaseTaskEntity
        if allDay {
            result = HomeBaseTaskEntity(try AllDayTaskStore.save(title: taskTitle, iconName: "checklist", date: date, in: context))
        } else {
            var draft = ScheduledTaskDraft(startingAt: date, durationMinutes: minutes)
            draft.title = taskTitle
            let task = try ScheduledTaskStore.save(draft, in: context)
            guard let entity = try PlanningShortcutService.entity(id: "task:\(task.id.uuidString)", in: context) else { throw ScheduledTaskError.scheduleChanged }
            result = entity
        }
        await PlanningShortcutService.refreshOutputs(in: context)
        return .result(value: result)
    }
}
