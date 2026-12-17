import AppIntents

struct CloseDayCompletedTaskOptions: DynamicOptionsProvider {
    @IntentParameterDependency<CloseHomeBaseDayIntent>(\.$date, \.$includeCalendar) var intent

    @MainActor func results() async throws -> [HomeBaseTaskEntity] {
        let container = try ModelContainerFactory.automationContainer()
        let day = intent?.date ?? .now
        let events = try PlanningShortcutService.calendarEvents(on: day, includeCalendar: intent?.includeCalendar ?? true)
        return try PlanningShortcutService.closeDayTasks(on: day, events: events, in: container.mainContext)
    }
}
