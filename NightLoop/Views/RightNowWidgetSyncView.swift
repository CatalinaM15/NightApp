import AppKit
import EventKit
import SwiftData
import SwiftUI

struct RightNowWidgetSyncView: View {
    @Environment(\.modelContext) private var context
    @AppStorage("timelineCalendarSelection") private var selection = ""
    @AppStorage("rightNowWidgetSyncError") private var syncError = ""
    @AppStorage("widgetRefreshRevision") private var refreshRevision = 0
    @State private var source = CalendarSyncService(eventStore: EKEventStore())
    @State private var revision = 0

    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .task(id: "\(selection)-\(revision)-\(refreshRevision)") {
                var forceReload = true
                while !Task.isCancelled {
                    do {
                        try RightNowSnapshotPublisher.publish(context: context, calendarSource: source, selection: CalendarSelection(storedValue: selection), forceReload: forceReload)
                        forceReload = false
                        syncError = ""
                    } catch { syncError = error.localizedDescription }
                    do { try await Task.sleep(for: .seconds(300)) }
                    catch { return }
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in revision += 1 }
            .onReceive(DistributedNotificationCenter.default().publisher(for: DailyTapQueue.changed)) { _ in revision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in revision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .calendarAccessDidChange)) { _ in revision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in revision += 1 }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in revision += 1 }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in revision += 1 }
    }
}
