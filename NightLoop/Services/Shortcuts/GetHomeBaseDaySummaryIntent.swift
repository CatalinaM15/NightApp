import AppIntents

struct GetHomeBaseDaySummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Day Summary"
    @Parameter(title: "Day") var date: Date?
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let container = try ModelContainerFactory.automationContainer()
        return .result(value: try PlanningShortcutService.summary(on: date ?? .now, in: container.mainContext))
    }
}
