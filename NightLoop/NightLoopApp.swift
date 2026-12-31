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
            // No views while testing: they sync notifications, calendars and widgets.
            if !ModelContainerFactory.isTesting {
                RootView()
                    .environmentObject(notificationDelegate)
                    .fontDesign(.rounded)
            }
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
            confirm.informativeText = "Choose a Daily period for each habit you're keeping. Trial habits go to \(HabitExchange.trialRoutineTitle). Week \(plan.from) – \(plan.to)."
            confirm.addButton(withTitle: "Import")
            confirm.addButton(withTitle: "Cancel")
            guard confirm.runModal() == .alertFirstButtonReturn else { return }
            var dailyPeriods: [String: DailyCarePeriod] = [:]
            for habit in plan.habits where habit.kind == .maintain {
                guard let period = chooseDailyPeriod(for: habit) else { return }
                dailyPeriods[habit.id] = period
            }
            let summary = try HabitExchange.importPlan(plan, dailyPeriods: dailyPeriods, in: modelContainer.mainContext)
            show("Habit plan imported", "\(summary.linked) linked to existing steps, \(summary.created) created, \(summary.moved) moved.")
        } catch {
            show("Could not import the habit plan", error.localizedDescription)
        }
    }

    private func chooseDailyPeriod(for habit: HabitPlanFile.Habit) -> DailyCarePeriod? {
        let alert = NSAlert()
        let periods = DailyCarePeriod.allCases
        alert.messageText = habit.title.trimmingCharacters(in: .whitespacesAndNewlines)
        alert.informativeText = "When should this habit appear in Daily?"
        for period in periods {
            alert.addButton(withTitle: period.title)
        }
        alert.addButton(withTitle: "Cancel Import").keyEquivalent = "\u{1b}"
        let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return periods.indices.contains(index) ? periods[index] : nil
    }

    private func exportHabitWeek() {
        do {
            let log = try HabitExchange.exportLog(in: modelContainer.mainContext)
            let open = DayClosingStore.openDays(from: log.from, to: log.to, today: .now, closed: Set(log.closedDays ?? []))
            if !open.isEmpty {
                let names = open.compactMap { HabitExchange.date($0)?.formatted(.dateTime.weekday(.abbreviated).day()) }
                let alert = NSAlert()
                alert.messageText = open.count == 1 ? "1 día sigue abierto" : "\(open.count) días siguen abiertos"
                alert.informativeText = "\(names.joined(separator: ", ")). En LifePlanner llegarán como \"sin registro\", no como no hechos."
                alert.addButton(withTitle: "Exportar")
                alert.addButton(withTitle: "Cancelar")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
            }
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
