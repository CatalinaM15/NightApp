import AppIntents

struct MoveHomeBaseTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Move Tasks"
    static var description = IntentDescription("Move selected tasks, preserving relative times and durations. Repeating tasks change only the selected occurrence. Conflicts stop the move.")
    @Parameter(title: "Tasks") var tasks: [HomeBaseTaskEntity]
    @Parameter(title: "First Task Starts At") var destination: Date
    @Parameter(title: "Check Selected Calendars", default: true) var includeCalendar: Bool

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[HomeBaseTaskEntity]> {
        let container = try ModelContainerFactory.automationContainer()
        let events = try PlanningShortcutService.eventsForMove(tasks: tasks, to: destination, includeCalendar: includeCalendar, in: container.mainContext)
        try PlanningShortcutService.move(ids: tasks.map(\.id), to: destination, events: events, in: container.mainContext)
        await PlanningShortcutService.refreshOutputs(in: container.mainContext)
        return .result(value: try tasks.compactMap { try PlanningShortcutService.entity(id: $0.id, in: container.mainContext) })
    }
}
