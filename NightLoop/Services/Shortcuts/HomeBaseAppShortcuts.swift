import AppIntents

struct HomeBaseAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: PrepareHomeBaseDayIntent(), phrases: ["Prepare my day with \(.applicationName)"], shortTitle: "Prepare My Day", systemImageName: "sun.max")
        AppShortcut(intent: CloseHomeBaseDayIntent(), phrases: ["Close my day with \(.applicationName)"], shortTitle: "Close My Day", systemImageName: "moon")
        AppShortcut(intent: AddHomeBaseTaskIntent(), phrases: ["Add a task in \(.applicationName)"], shortTitle: "Add Task", systemImageName: "plus")
        AppShortcut(intent: RunningLateIntent(), phrases: ["I am running late in \(.applicationName)"], shortTitle: "I’m Running Late", systemImageName: "clock.arrow.circlepath")
        AppShortcut(intent: CompleteCardIntent(), phrases: ["Complete a card in \(.applicationName)"], shortTitle: "Complete Card", systemImageName: "checkmark.circle")
    }
}
