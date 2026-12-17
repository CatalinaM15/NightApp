import AppIntents

struct FindHomeBaseTasksIntent: AppIntent {
    static var title: LocalizedStringResource = "Find Tasks"
    @Parameter(title: "Day") var date: Date
    @Parameter(title: "Filter", default: .all) var filter: ShortcutTaskFilter

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[HomeBaseTaskEntity]> {
        let container = try ModelContainerFactory.automationContainer()
        let tasks = try PlanningShortcutService.tasks(on: date, in: container.mainContext).filter {
            switch filter {
            case .all: true
            case .unfinished: !$0.allDay && !$0.completed
            case .completed: !$0.allDay && $0.completed
            case .allDay: $0.allDay
            }
        }
        return .result(value: tasks)
    }
}
