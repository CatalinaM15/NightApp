import AppIntents

struct RunningLateIntent: AppIntent {
    static var title: LocalizedStringResource = "I’m Running Late"
    static var description = IntentDescription("Shift unfinished timed tasks starting at or after a chosen time today. Leave From Time empty to start now. Completed and all-day tasks stay unchanged. A conflict stops the whole move.")
    @Parameter(title: "From Time", kind: .time) var from: Date?
    @Parameter(title: "Minutes Late", default: 15) var minutes: Int
    @Parameter(title: "Check Selected Calendars", default: true) var includeCalendar: Bool

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard (1...1440).contains(minutes) else { throw ScheduledTaskError.invalidDuration }
        let container = try ModelContainerFactory.automationContainer()
        let context = container.mainContext
        let start = try PlanningShortcutService.runningLateStart(time: from)
        let tasks = try PlanningShortcutService.tasks(on: start, in: context).filter { !$0.allDay && !$0.completed && $0.date >= start }
        guard let first = tasks.first else { return .result(value: "No remaining timed tasks to move.") }
        let destination = first.date.addingTimeInterval(Double(minutes) * 60)
        let events = try PlanningShortcutService.eventsForMove(tasks: tasks, to: destination, includeCalendar: includeCalendar, in: context)
        try PlanningShortcutService.move(ids: tasks.map(\.id), to: destination, events: events, in: context)
        await PlanningShortcutService.refreshOutputs(in: context)
        return .result(value: "Moved \(tasks.count) tasks \(minutes) minutes later.")
    }
}
