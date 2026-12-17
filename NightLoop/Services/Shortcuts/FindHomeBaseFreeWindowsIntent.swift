import AppIntents

struct FindHomeBaseFreeWindowsIntent: AppIntent {
    static var title: LocalizedStringResource = "Find Free Windows"
    @Parameter(title: "Day") var date: Date
    @Parameter(title: "From Hour", default: 8) var startHour: Int
    @Parameter(title: "Until Hour", default: 22) var endHour: Int
    @Parameter(title: "Minimum Minutes", default: 15) var minutes: Int
    @Parameter(title: "Include Selected Calendars", default: true) var includeCalendar: Bool

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<[HomeBaseFreeWindow]> {
        let container = try ModelContainerFactory.automationContainer()
        let events = try PlanningShortcutService.calendarEvents(on: date, includeCalendar: includeCalendar)
        return .result(value: try PlanningShortcutService.freeWindows(on: date, startHour: startHour, endHour: endHour,
            minimumMinutes: minutes, events: events, after: Calendar.current.isDateInToday(date) ? .now : nil, in: container.mainContext))
    }
}
