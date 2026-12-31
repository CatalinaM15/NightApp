import EventKit
import Foundation
import SwiftData

/// KMomentum ticks "Ejercicio" in the Reminders list "Hábitos diarios"; Daily follows it.
@MainActor
enum ExerciseReminderSync {
    static let listName = "Hábitos diarios", title = "Ejercicio"
    private static let store = EKEventStore()

    /// The completion dates of the last week, so a day is not lost if HomeBase was closed.
    static func completionDates(now: Date = .now, calendar: Calendar = .autoupdatingCurrent) async -> [Date] {
        // Never prompts: Inbox already asks for Reminders access.
        guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else { return [] }
        let lists = store.calendars(for: .reminder).filter {
            $0.title.compare(listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        guard !lists.isEmpty, let from = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)) else { return [] }
        let predicate = store.predicateForCompletedReminders(withCompletionDateStarting: from, ending: now, calendars: lists)
        return await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { @Sendable found in
                continuation.resume(returning: (found ?? [])
                    .filter { $0.title?.compare("Ejercicio", options: .caseInsensitive) == .orderedSame }
                    .compactMap(\.completionDate))
            }
        }
    }

    // shortcut: unchecking by hand is redone on the next sync while the reminder stays completed.
    static func apply(_ dates: [Date], calendar: Calendar = .autoupdatingCurrent, in context: ModelContext) throws {
        for date in dates {
            let history = try context.fetch(FetchDescriptor<SlotSelectionHistory>())
            if let selection = history.first(where: { $0.category == RotatingCardCategory.exercise.rawValue
                && calendar.isDate($0.date, inSameDayAs: date) }) {
                try TodayCardsStore.complete(selection, at: date, in: context)
            } else {
                context.insert(SlotSelectionHistory(category: .exercise, optionName: "KMomentum", date: date,
                                                    completedAt: date, calendar: calendar))
                try context.save()
            }
        }
    }
}

/// Shows today's Daily in the same list: one reminder per circle (eight for water), ticked as the circle fills.
// Both ways, for today only. shortcut: it runs while HomeBase is open; other days' phone ticks (bar Ejercicio) are not read.
@MainActor
enum DailyReminderSync {
    struct Item: Equatable {
        let title: String
        /// How many reminders of this name are ticked, out of `total`.
        let done: Int
        let total: Int
        init(title: String, done: Int, total: Int) { (self.title, self.done, self.total) = (title, done, total) }
        init(title: String, done: Bool) { self.init(title: title, done: done ? 1 : 0, total: 1) }
    }
    /// `reopen` unticks, `complete` ticks open reminders (creating any that are missing), `create` adds unticked ones.
    struct Plan: Equatable {
        var reopen = 0, complete = 0, create = 0
    }

    /// The side that changed since the last sync wins; with no last sync, a tick on either side is kept.
    static func merge(app: Int, phone: Int, last: Int?) -> Int {
        guard let last else { return max(app, phone) }
        return app != last ? app : phone
    }

    /// Unticked reminders still missing for tomorrow. A tick beyond today's own is one of tomorrow's, already used.
    static func prepare(total: Int, open: Int, completedToday: Int, doneToday: Int) -> Int {
        max(0, total - open - max(0, completedToday - doneToday))
    }

    static func plan(done: Int, total: Int, open: Int, completedToday: Int) -> Plan {
        var plan = Plan()
        plan.complete = max(0, done - completedToday)
        plan.reopen = done < total ? max(0, completedToday - done) : 0
        let ticked = completedToday + plan.complete - plan.reopen
        let unticked = max(0, open - plan.complete) + plan.reopen
        plan.create = max(0, total - ticked - unticked)
        return plan
    }

    private static let store = EKEventStore()
    private static let lastKey = "dailyReminderSync"
    /// Goes up when phone ticks reach the app, so a request made before that is dropped as stale.
    private static var generation = 0
    private static var last: Task<Void, Error>?

    /// Runs one at a time, so two quick clicks cannot create the same reminder twice.
    /// `apply` sets a circle in the app to what was ticked on the phone.
    static func sync(_ items: [Item], tomorrow: [Item], on date: Date, apply: @escaping (String, Int) -> Void) async throws {
        let previous = last, requested = generation
        let task = Task { @MainActor in
            _ = await previous?.result
            try await write(items, tomorrow: tomorrow, on: date, requested: requested, apply: apply)
        }
        last = task
        try await task.value
    }

    private static func write(_ items: [Item], tomorrow: [Item], on date: Date, requested: Int, apply: (String, Int) -> Void) async throws {
        guard !ModelContainerFactory.isTesting, Calendar.autoupdatingCurrent.isDateInToday(date),
              EKEventStore.authorizationStatus(for: .reminder) == .fullAccess,
              let list = store.calendars(for: .reminder).first(where: {
                  $0.title.compare(ExerciseReminderSync.listName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
              }) else { return }
        var existing: [EKReminder] = await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: store.predicateForReminders(in: [list])) { @Sendable found in
                continuation.resume(returning: found ?? [])
            }
        }
        // An open reminder under an earlier name takes the new one, so none is left over.
        for (title, renamed) in [("Medicina", "Medicina mañana"), ("Skincare", "Skincare mañana"), ("Prep", "Preparar mañana")] {
            if items.contains(where: { $0.title == renamed }), !existing.contains(where: { $0.title == renamed }),
               let old = existing.first(where: { $0.title == title && !$0.isCompleted }) {
                old.title = renamed
                try store.save(old, commit: true)
            }
        }
        guard requested == generation else { return }
        let day = CivilDay(date: date).key
        let saved = UserDefaults.standard.dictionary(forKey: lastKey) as? [String: Int] ?? [:]
        var synced = saved.filter { $0.key.hasPrefix(day) }
        var pulled: [(String, Int)] = []
        for item in items {
            let matches = existing.filter { $0.title?.compare(item.title, options: .caseInsensitive) == .orderedSame }
            let open = matches.filter { !$0.isCompleted }
            let today = matches.filter { $0.completionDate.map(Calendar.autoupdatingCurrent.isDateInToday) == true }
            let key = "\(day) \(item.title)"
            let done = merge(app: item.done, phone: min(today.count, item.total), last: synced[key])
            let plan = plan(done: done, total: item.total, open: open.count, completedToday: today.count)
            func new() -> EKReminder {
                let reminder = EKReminder(eventStore: store)
                reminder.calendar = list
                reminder.title = item.title
                existing.append(reminder)
                return reminder
            }
            let ticks = Array(open.prefix(plan.complete)) + (0..<max(0, plan.complete - open.count)).map { _ in new() }
            let changes = ticks.map { ($0, true) } + today.prefix(plan.reopen).map { ($0, false) }
                + (0..<plan.create).map { _ in (new(), false) }
            for (reminder, completed) in changes {
                reminder.isCompleted = completed
                try store.save(reminder, commit: true)
            }
            synced[key] = done
            if done != item.done { pulled.append((item.title, done)) }
        }
        for item in tomorrow {
            let matches = existing.filter { $0.title?.compare(item.title, options: .caseInsensitive) == .orderedSame }
            let ticked = matches.filter { $0.completionDate.map(Calendar.autoupdatingCurrent.isDateInToday) == true }.count
            let need = prepare(total: item.total, open: matches.filter { !$0.isCompleted }.count, completedToday: ticked,
                               doneToday: items.first { $0.title == item.title }?.done ?? 0)
            for _ in 0..<need {
                let reminder = EKReminder(eventStore: store)
                reminder.calendar = list
                reminder.title = item.title
                try store.save(reminder, commit: true)
            }
        }
        UserDefaults.standard.set(synced, forKey: lastKey)
        if !pulled.isEmpty { generation += 1 }
        for (title, done) in pulled { apply(title, done) }
    }
}
