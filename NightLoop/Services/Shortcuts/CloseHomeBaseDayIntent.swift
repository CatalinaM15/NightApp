import AppIntents

struct CloseHomeBaseDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Close My Day"
    static var description = IntentDescription("Select completed tasks from one checklist, then confirm deletion of the remaining unfinished tasks and calendar events. Repeating tasks affect only this occurrence. Optional carryover moves one-off tasks instead.")
    @Parameter(title: "Day to Close") var date: Date?
    @Parameter(title: "Move Unfinished One-Off Tasks", default: false) var moveUnfinished: Bool
    @Parameter(title: "Move to Day") var destinationDay: Date?
    @Parameter(title: "Include Selected Calendars", default: true) var includeCalendar: Bool
    @Parameter(title: "Completed Tasks", optionsProvider: CloseDayCompletedTaskOptions())
    var completedTasks: [HomeBaseTaskEntity]?
    @Parameter(title: "Delete Remaining Tasks", default: false) var deleteRemaining: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Close \(\.$date)") {
            \.$completedTasks
            \.$moveUnfinished
            \.$destinationDay
            \.$includeCalendar
        }
    }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let container = try ModelContainerFactory.automationContainer()
        let context = container.mainContext
        let day = date ?? .now
        if !moveUnfinished {
            let events = try PlanningShortcutService.calendarEvents(on: day, includeCalendar: includeCalendar)
            let tasks = try PlanningShortcutService.closeDayTasks(on: day, events: events, in: context)
            guard !tasks.isEmpty else { return .result(value: "No unfinished tasks or calendar events to review.") }
            guard let completedTasks else {
                throw $completedTasks.needsValueError("Select all the tasks you completed, then choose Done.")
            }
            let reviewedIDs = Set(tasks.map(\.id))
            let completedIDs = completedTasks.map(\.id)
            try PlanningShortcutService.completeCloseDayTasks(ids: completedIDs, on: day, events: events, in: context)
            await PlanningShortcutService.refreshOutputs(in: context)
            let completedCount = completedIDs.count
            let remaining = try PlanningShortcutService.closeDayTasks(on: day, events: events, in: context).filter { reviewedIDs.contains($0.id) }
            guard !remaining.isEmpty else { return .result(value: "Completed \(completedCount) tasks. No unfinished tasks remain from this review.") }
            let policy = CalendarEditingPolicy(storedValue: UserDefaults.standard.string(forKey: CalendarEditingPolicy.storageKey) ?? "")
            let deletable = PlanningShortcutService.deletableCloseDayTasks(remaining, events: events, policy: policy)
            let protectedCount = remaining.count - deletable.count
            let protectedNote = protectedCount == 0 ? "" : " Kept \(protectedCount) locked or read-only calendar events."
            guard !deletable.isEmpty else {
                return .result(value: "Completed \(completedCount) tasks.\(protectedNote)")
            }
            let list = deletable.map {
                "• \($0.title) · \($0.allDay ? "All day" : $0.date.formatted(date: .omitted, time: .shortened))\($0.calendarName.map { " · " + $0 } ?? "")"
            }.joined(separator: "\n")
            let confirmed = try await $deleteRemaining.requestConfirmation(for: true,
                dialog: IntentDialog(stringLiteral: "Delete these unfinished tasks and events? Calendar events will be deleted from their original calendars. Repeating items affect only this occurrence.\n\(list)\(protectedNote)"))
            guard confirmed else { return .result(value: "Completed \(completedCount) tasks. Kept \(remaining.count) unfinished items.") }
            try PlanningShortcutService.deleteUnfinished(ids: deletable.map(\.id), on: day, events: events, in: context)
            await PlanningShortcutService.refreshOutputs(in: context)
            return .result(value: "Completed \(completedCount) tasks and deleted \(deletable.count) unfinished items.\(protectedNote)")
        }
        let now = Date.now
        let unfinished = try PlanningShortcutService.occurrences(on: day, in: context).filter {
            let running = $0.draft.startDate <= now && $0.draft.startDate.addingTimeInterval(Double($0.draft.durationMinutes) * 60) > now
            return !$0.isCompleted && !$0.isRecurring && !running && DayMarker(title: $0.draft.title) == nil
        }
        guard moveUnfinished, !unfinished.isEmpty else {
            return .result(value: try PlanningShortcutService.summary(on: day, in: context) + " \(unfinished.count) unfinished one-off tasks. Nothing moved.")
        }
        let calendar = Calendar.autoupdatingCurrent
        let destination = destinationDay ?? calendar.date(byAdding: .day, value: 1, to: day)!
        guard calendar.startOfDay(for: destination) > calendar.startOfDay(for: day) else { throw ScheduledTaskError.invalidDate }
        let sorted = unfinished.sorted { $0.draft.startDate < $1.draft.startDate }.map(HomeBaseTaskEntity.init)
        let clock = calendar.dateComponents([.hour, .minute, .second], from: sorted[0].date)
        let start = calendar.date(bySettingHour: clock.hour ?? 9, minute: clock.minute ?? 0, second: clock.second ?? 0, of: destination)!
        let events = try PlanningShortcutService.eventsForMove(tasks: sorted, to: start, includeCalendar: includeCalendar, in: context)
        try PlanningShortcutService.move(ids: sorted.map(\.id), to: start, events: events, in: context)
        await PlanningShortcutService.refreshOutputs(in: context)
        return .result(value: "Moved \(sorted.count) unfinished tasks to \(destination.formatted(date: .abbreviated, time: .omitted)).")
    }
}

