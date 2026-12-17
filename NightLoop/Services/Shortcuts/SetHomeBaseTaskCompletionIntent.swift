import AppIntents

struct SetHomeBaseTaskCompletionIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Task Completion"
    static var description = IntentDescription("Complete or reopen timed tasks. All-day tasks have no completion state.")
    @Parameter(title: "Tasks") var tasks: [HomeBaseTaskEntity]
    @Parameter(title: "Completed", default: true) var completed: Bool
    @MainActor func perform() async throws -> some IntentResult {
        let container = try ModelContainerFactory.automationContainer()
        guard !tasks.contains(where: \.allDay) else {
            throw CocoaError(.validationMissingMandatoryProperty, userInfo: [NSLocalizedDescriptionKey: "All-day tasks have no completion state. Select timed tasks instead."])
        }
        try PlanningShortcutService.complete(ids: tasks.map(\.id), completed: completed, in: container.mainContext)
        await PlanningShortcutService.refreshOutputs(in: container.mainContext)
        return .result()
    }
}
