import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@main
struct NightLoopApp: App {
    @NSApplicationDelegateAdaptor(PlanningNotificationDelegate.self) private var notificationDelegate
    private let modelContainer: ModelContainer

    init() {
        do {
            modelContainer = try ModelContainerFactory.makeContainer()
        } catch {
            fatalError("Unable to create NightLoop's local data store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(notificationDelegate)
                .fontDesign(.rounded)
        }
        .defaultSize(width: 420, height: 760)
        .windowResizability(.contentMinSize)
        .modelContainer(modelContainer)
        .commands {
            CommandGroup(after: .importExport) {
                Button("Import LifePlanner Habit Plan…") { importHabitPlan() }
                Button("Export Habit Week for LifePlanner…") { exportHabitWeek() }
            }
        }

        Settings {
            SettingsView()
                .fontDesign(.rounded)
        }
    }

    // Menu-only entry points: no new screens, so HomeBase's look stays as it is.
    private func importHabitPlan() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let plan = try HabitExchange.decodePlan(Data(contentsOf: url))
            let confirm = NSAlert()
            confirm.messageText = "Import \(plan.habits.count) habits from LifePlanner?"
            confirm.informativeText = "Kept habits go to Daily; new ones go to \(HabitExchange.trialRoutineTitle). No step or history is deleted. Week \(plan.from) – \(plan.to)."
            confirm.addButton(withTitle: "Import")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
            let summary = try HabitExchange.importPlan(plan, in: modelContainer.mainContext)
            show("Habit plan imported", "\(summary.linked) linked to existing steps, \(summary.created) created, \(summary.moved) moved.")
        } catch {
            show("Could not import the habit plan", error.localizedDescription)
        }
    }

    private func exportHabitWeek() {
        do {
            let log = try HabitExchange.exportLog(in: modelContainer.mainContext)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(log)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "HomeBase-habits-\(log.from).json"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
        } catch {
            show("Could not export the habit week", error.localizedDescription)
        }
    }

    private func show(_ title: String, _ message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }
}
