import AppKit
import EventKit
import Foundation
import Combine

@MainActor
final class CalendarSettingsViewModel: ObservableObject {
    @Published private(set) var permissionState: CalendarPermissionState
    @Published private(set) var isRequesting = false
    @Published private(set) var calendars: [EKCalendar] = []
    @Published var errorMessage: String?

    private let source: any CalendarEventSource

    convenience init(eventStore: EKEventStore = EKEventStore()) {
        self.init(source: CalendarSyncService(eventStore: eventStore))
    }

    init(source: any CalendarEventSource) {
        self.source = source
        permissionState = source.permissionState
    }

    var statusDescription: String {
        switch permissionState {
        case .fullAccess: "Connected — events are visible. Unlock calendars to edit their times."
        case .notDetermined: "Not connected."
        case .denied: "Access is disabled in System Settings."
        case .restricted: "Calendar access is restricted on this Mac."
        case .writeOnly: "Full calendar access is required to read events."
        case .unknown: "Calendar permission is currently unavailable."
        }
    }

    func refresh() {
        source.refreshAccess()
        permissionState = source.permissionState
        calendars = permissionState == .fullAccess ? source.availableCalendars() : []
        if permissionState == .fullAccess { errorMessage = nil }
    }

    func checkAgain() {
        refresh()
        NotificationCenter.default.post(name: .calendarAccessDidChange, object: nil)
    }

    func connect() async {
        isRequesting = true
        defer { isRequesting = false }
        do {
            _ = try await source.requestFullAccess()
            refresh()
            errorMessage = nil
        } catch {
            refresh()
            errorMessage = error.localizedDescription
        }
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }
}
