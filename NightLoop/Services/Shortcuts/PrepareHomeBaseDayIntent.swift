import AppIntents

struct PrepareHomeBaseDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Prepare My Day"
    static var description = IntentDescription("Build a morning briefing from existing plans and available time. This action does not rearrange tasks.")
    @Parameter(title: "Day") var date: Date?
    @Parameter(title: "Include Selected Calendars", default: true) var includeCalendar: Bool
    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let container = try ModelContainerFactory.automationContainer()
        let day = date ?? .now
        let events = try PlanningShortcutService.calendarEvents(on: day, includeCalendar: includeCalendar)
        let free = try PlanningShortcutService.freeWindows(on: day, startHour: 8, endHour: 22, minimumMinutes: 15,
            events: events, after: Calendar.current.isDateInToday(day) ? .now : nil, in: container.mainContext)
        let windows = free.map { "\($0.start.formatted(date: .omitted, time: .shortened))–\($0.end.formatted(date: .omitted, time: .shortened))" }.joined(separator: ", ")
        let calendarSummary = includeCalendar ? "\(events.filter { !$0.isAllDay }.count) calendar events." : "Calendars excluded."
        return .result(value: try PlanningShortcutService.summary(on: day, in: container.mainContext) + " \(calendarSummary) Free windows: \(windows.isEmpty ? "none" : windows).")
    }
}
