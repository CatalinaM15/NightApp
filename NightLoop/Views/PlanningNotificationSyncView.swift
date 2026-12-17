import AppKit
import SwiftData
import SwiftUI

struct PlanningNotificationSyncView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("timelineStartNotifications") private var starts = true
    @AppStorage("timelineOverdueNotifications") private var overdue = true
    @AppStorage("weeklyMaintenanceNotifications") private var maintenance = true
    @State private var revision = 0
    @State private var errorMessage: String?

    private var syncID: String { "\(starts)-\(overdue)-\(maintenance)-\(revision)" }

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .task(id: syncID) {
                while !Task.isCancelled {
                    await synchronize()
                    do { try await Task.sleep(for: .seconds(60)) }
                    catch { return }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in revision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .calendarAccessDidChange)) { _ in revision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in revision += 1 }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in revision += 1 }
            .alert("Notifications Could Not Be Updated", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) { }
            } message: { Text(errorMessage ?? "Please try again.") }
    }

    @MainActor private func synchronize() async {
        do {
            let now = Date.now
            let tasks = try context.fetch(FetchDescriptor<ScheduledTask>())
            let schedules = try context.fetch(FetchDescriptor<ScheduledTaskSchedule>())
            let records = try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>())
            let timeline = PlanningNotificationPlan.timeline(tasks: tasks, schedules: schedules, records: records, now: now)
            let items = try context.fetch(FetchDescriptor<MaintenanceItem>())
            let weekly = maintenance ? PlanningNotificationPlan.maintenance(items: items, now: now) : []
            // shortcut: queue the next 48 starts within 28 days and four Saturdays; refresh on launch, saves, wake, and each minute.
            try await PlanningNotificationScheduler.shared.synchronize(alerts: (starts ? timeline.alerts : []) + weekly,
                overdueCount: overdue ? timeline.overdue.count : 0, overdueDate: timeline.overdue.first?.draft.startDate, now: now)
        } catch is CancellationError { }
        catch { errorMessage = error.localizedDescription }
    }
}
