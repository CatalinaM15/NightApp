import AppKit
import EventKit
import SwiftUI

struct SettingsView: View {
    @AppStorage("floatsAboveOtherWindows") private var floatsAboveOtherWindows = true
    @AppStorage("joinsAllSpaces") private var joinsAllSpaces = false
    @AppStorage("nightlyReminderEnabled") private var reminderEnabled = false
    @AppStorage("nightlyReminderHour") private var reminderHour = 21
    @AppStorage("nightlyReminderMinute") private var reminderMinute = 0
    @AppStorage("timelineStartNotifications") private var timelineStarts = true
    @AppStorage("timelineOverdueNotifications") private var timelineOverdue = true
    @AppStorage("weeklyMaintenanceNotifications") private var weeklyMaintenance = true
    @AppStorage("rightNowWidgetSyncError") private var widgetSyncError = ""
    @AppStorage("widgetRefreshRevision") private var widgetRefreshRevision = 0
    @AppStorage("planningNotificationSyncError") private var notificationSyncError = ""

    @StateObject private var calendar = CalendarSettingsViewModel()
    @State private var reminderError: String?
    @AppStorage("todayCalendarSelection") private var storedCalendarSelection = ""

    var body: some View {
        Form {
            Section("Window") {
                Toggle("Keep HomeBase above other windows", isOn: $floatsAboveOtherWindows)
                Toggle("Show on every desktop Space", isOn: $joinsAllSpaces)
                Text("HomeBase remembers the panel’s size and position automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Planning Notifications") {
                if !notificationSyncError.isEmpty { Text(notificationSyncError).font(.caption).foregroundStyle(.red) }
                Toggle("Notify when timeline tasks start", isOn: $timelineStarts)
                Toggle("Review 4 or more overdue tasks, once per day", isOn: $timelineOverdue)
                Toggle("Saturday care check at 9 a.m.", isOn: $weeklyMaintenance)
                Text("Weekly care includes overdue items and items due within seven days. Weekly chores and items without history are excluded.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Open Notification Settings") { openNotificationSettings() }
            }

            Section("Desktop Widgets") {
                Button("Refresh Widgets") { widgetRefreshRevision += 1 }
                Text("Add Right Now, Day Timeline, Coming Due, or Today’s Cards from the HomeBase desktop widget gallery. Completion buttons open HomeBase to save changes.")
                    .font(.caption)
                if !widgetSyncError.isEmpty {
                    Text(widgetSyncError).font(.caption).foregroundStyle(.red)
                }
            }

            Section("Nightly Ritual Reminder") {
                Button("Open Notification Settings") { openNotificationSettings() }
                Toggle("Remind me each evening", isOn: $reminderEnabled)
                DatePicker(
                    "Reminder time",
                    selection: reminderDate,
                    displayedComponents: .hourAndMinute
                )
                .disabled(!reminderEnabled)
                Text("The reminder is scheduled locally on this Mac. Nothing is uploaded.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Calendar") {
                Label(calendar.statusDescription, systemImage: calendar.permissionState == .fullAccess ? "checkmark.circle.fill" : "calendar")
                    .foregroundStyle(calendar.permissionState == .fullAccess ? .green : .secondary)
                HStack {
                    if calendar.permissionState == .notDetermined || calendar.permissionState == .writeOnly {
                        Button("Connect Calendar") { Task { await calendar.connect() } }
                            .disabled(calendar.isRequesting)
                    } else if calendar.permissionState != .restricted {
                        Button("Open Calendar Privacy Settings") { calendar.openPrivacySettings() }
                    }
                    Button("Check Again") { calendar.checkAgain() }
                        .disabled(calendar.isRequesting)
                }
                if let error = calendar.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
                if calendar.permissionState == .fullAccess {
                    DisclosureGroup("Choose Calendars for Today and Tomorrow") {
                        CalendarSelectionView(calendars: calendar.calendars, selection: Binding(
                            get: { CalendarSelection(storedValue: storedCalendarSelection) },
                            set: { storedCalendarSelection = $0.storedValue }
                        ))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(12)
        .frame(width: 500, height: 430)
        .task { calendar.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .calendarAccessDidChange)) { _ in calendar.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in calendar.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in calendar.refresh() }
        .onChange(of: reminderEnabled) { _, enabled in updateReminder(enabled: enabled) }
        .onChange(of: reminderHour) { _, _ in updateReminder(enabled: reminderEnabled) }
        .onChange(of: reminderMinute) { _, _ in updateReminder(enabled: reminderEnabled) }
        .alert("Reminder Could Not Be Enabled", isPresented: Binding(
            get: { reminderError != nil },
            set: { if !$0 { reminderError = nil } }
        )) {
            Button("Open Notification Settings") { openNotificationSettings() }
            Button("OK", role: .cancel) {}
        } message: {
            Text(reminderError ?? "Please check Notification settings for HomeBase.")
        }
    }

    private var reminderDate: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: reminderHour, minute: reminderMinute)) ?? .now
            },
            set: { date in
                let components = Calendar.current.dateComponents([.hour, .minute], from: date)
                reminderHour = components.hour ?? 21
                reminderMinute = components.minute ?? 0
            }
        )
    }

    private func updateReminder(enabled: Bool) {
        let time = NightlyReminderTime(hour: reminderHour, minute: reminderMinute)
        Task {
            do {
                if enabled {
                    try await NightlyReminderScheduler.shared.enable(at: time)
                } else {
                    await NightlyReminderScheduler.shared.disable()
                }
            } catch {
                reminderEnabled = false
                reminderError = error.localizedDescription
            }
        }
    }

    private func openNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") else { return }
        NSWorkspace.shared.open(url)
    }
}
