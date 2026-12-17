import AppKit
import EventKit
import Foundation
import Combine

@MainActor
final class TomorrowEventsViewModel: ObservableObject {
    @Published private(set) var permissionState: CalendarPermissionState
    @Published private(set) var calendars: [EKCalendar] = []
    @Published private(set) var events: [NightLoopCalendarEvent] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let source: any CalendarEventSource

    convenience init(eventStore: EKEventStore = EKEventStore()) {
        self.init(source: CalendarSyncService(eventStore: eventStore))
    }

    init(source: any CalendarEventSource) {
        self.source = source
        permissionState = source.permissionState
    }

    func refresh(for date: Date, selection: CalendarSelection = CalendarSelection(), entireWeek: Bool = false) async {
        source.refreshAccess()
        permissionState = source.permissionState
        guard permissionState == .fullAccess else {
            events = []
            calendars = []
            errorMessage = nil
            return
        }

        isLoading = true
        defer { isLoading = false }
        do {
            calendars = source.availableCalendars()
            let fetched = try source.fetchEvents(on: date, calendar: .autoupdatingCurrent, selection: selection, entireWeek: entireWeek)
            permissionState = source.permissionState
            if permissionState == .fullAccess { events = fetched }
            else { events = []; calendars = [] }
            errorMessage = nil
        } catch {
            permissionState = source.permissionState
            events = []
            if permissionState != .fullAccess { calendars = [] }
            errorMessage = error.localizedDescription
        }
    }

    func requestAccess(for date: Date, selection: CalendarSelection = CalendarSelection(), entireWeek: Bool = false) async {
        isLoading = true
        defer { isLoading = false }
        do {
            if source.permissionState == .notDetermined || source.permissionState == .writeOnly {
                _ = try await source.requestFullAccess()
            }
            permissionState = source.permissionState
            await refresh(for: date, selection: selection, entireWeek: entireWeek)
        } catch {
            permissionState = source.permissionState
            if permissionState != .fullAccess { events = []; calendars = [] }
            errorMessage = error.localizedDescription
        }
    }

    func openCalendarPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }
}
