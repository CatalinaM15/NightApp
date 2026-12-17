import EventKit
import SwiftData
import SwiftUI

struct DoctorAppointmentEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let item: MaintenanceItem
    let appointment: DoctorAppointment?
    @State private var eventStore = EKEventStore()
    @State private var calendars: [EKCalendar] = []
    @State private var events: [EKEvent] = []
    @State private var choice: DoctorAppointmentCalendarChoice
    @State private var calendarID: String
    @State private var selectedEventID = ""
    @State private var start: Date
    @State private var end: Date
    @State private var errorMessage: String?
    @State private var confirmsCancellation = false
    @State private var loadingCalendars = false

    init(item: MaintenanceItem, appointment: DoctorAppointment?) {
        self.item = item
        self.appointment = appointment
        let start = appointment?.start ?? Date.now.addingTimeInterval(86_400)
        _start = State(initialValue: start)
        _end = State(initialValue: appointment?.end ?? start.addingTimeInterval(3_600))
        _calendarID = State(initialValue: appointment?.calendarID ?? "")
        _choice = State(initialValue: appointment?.eventID.isEmpty != false ? .local : .existing)
    }

    private func eventKey(_ event: EKEvent) -> String {
        "\(event.eventIdentifier ?? event.calendarItemIdentifier)-\(event.startDate.timeIntervalSinceReferenceDate)"
    }

    private var selectedEvent: EKEvent? { events.first { eventKey($0) == selectedEventID } }
    private var writableCalendars: [EKCalendar] { calendars.filter(\.allowsContentModifications) }
    private var displayedCalendars: [EKCalendar] { choice == .create ? writableCalendars : calendars }
    private var canSave: Bool {
        if choice == .existing { return !loadingCalendars && selectedEvent != nil }
        guard (try? DoctorAppointmentService.sameDayEnd(start: start, endTime: end)) != nil else { return false }
        return choice == .local || (!loadingCalendars && writableCalendars.contains { $0.calendarIdentifier == calendarID })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Schedule Visit: \(item.title)").font(.title2.weight(.semibold))
            Picker("Save visit", selection: $choice) {
                ForEach(DoctorAppointmentCalendarChoice.allCases) { choice in
                    Text(choice.title).tag(choice)
                }
            }
            DatePicker("Date", selection: $start, displayedComponents: .date)
            if choice != .local {
                Picker("Calendar", selection: $calendarID) {
                    Text("Choose a calendar").tag("")
                    ForEach(displayedCalendars, id: \.calendarIdentifier) { calendar in
                        Text("\(calendar.title) · \(calendar.source.title)").tag(calendar.calendarIdentifier)
                    }
                }
                if loadingCalendars { ProgressView().controlSize(.small) }
            }
            if choice == .existing {
                Picker("Existing event", selection: $selectedEventID) {
                    Text("Choose an event").tag("")
                    ForEach(events, id: \.calendarItemIdentifier) { event in
                        Text("\(event.startDate.formatted(date: .omitted, time: .shortened)) · \(event.title ?? "Untitled Event")")
                            .tag(eventKey(event))
                    }
                }
                if let event = selectedEvent {
                    Text("\(event.startDate.formatted(date: .omitted, time: .shortened))–\(event.endDate.formatted(date: .omitted, time: .shortened))")
                } else if !calendarID.isEmpty && !loadingCalendars {
                    Text("No event selected. Choose the date and calendar of your appointment.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text("Uses the event's date and hours. No calendar event is created or changed.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                DatePicker("Starts", selection: $start, displayedComponents: .hourAndMinute)
                DatePicker("Ends", selection: $end, displayedComponents: .hourAndMinute)
                Text(choice == .local ? "Saved only in HomeBase. Your calendar is unchanged." :
                     appointment?.eventID.isEmpty == false ? "Updates the linked calendar event." : "Creates one event in the selected calendar.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if appointment?.eventID.isEmpty == false && choice != .create {
                Text("The existing calendar event will be kept.").font(.caption).foregroundStyle(.secondary)
            }
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.red) }
            if appointment != nil {
                Button("Remove Scheduled Visit", role: .destructive) { confirmsCancellation = true }
            }
            HStack {
                Button("Close", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(24).frame(width: 460)
        .foregroundStyle(JournalPalette.paperInk)
        .background(JournalPalette.plannerSheet)
        .tint(JournalPalette.plannerAccent)
        .task(id: choice) {
            errorMessage = nil
            guard choice != .local else { return }
            loadingCalendars = true
            defer { loadingCalendars = false }
            do {
                let service = CalendarSyncService(eventStore: eventStore)
                if service.permissionState != .fullAccess {
                    guard try await service.requestFullAccess() else { throw CalendarSyncError.accessUnavailable }
                }
                calendars = service.availableCalendars()
                if displayedCalendars.isEmpty { errorMessage = "No available calendars for this option." }
                loadEvents()
            } catch { errorMessage = error.localizedDescription }
        }
        .onChange(of: calendarID) { _, _ in loadEvents() }
        .onChange(of: Calendar.autoupdatingCurrent.startOfDay(for: start)) { _, _ in loadEvents() }
        .confirmationDialog("Remove this scheduled visit?", isPresented: $confirmsCancellation) {
            Button("Remove Only from HomeBase", role: .destructive) { remove(deleteCalendarEvent: false) }
            if appointment?.eventID.isEmpty == false {
                Button("Cancel in HomeBase and Calendar", role: .destructive) { remove(deleteCalendarEvent: true) }
            }
        } message: { Text("Removing only from HomeBase keeps the original calendar event.") }
    }

    private func loadEvents() {
        selectedEventID = ""
        events = []
        guard choice == .existing, !calendarID.isEmpty else { return }
        do {
            events = try DoctorAppointmentService.availableVisits(on: start, calendarID: calendarID, eventStore: eventStore)
            if let appointment, let event = events.first(where: { $0.eventIdentifier == appointment.eventID && $0.startDate == appointment.start }) {
                selectedEventID = eventKey(event)
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func save() {
        do {
            switch choice {
            case .local:
                try DoctorAppointmentService.saveLocal(item: item, appointment: appointment, start: start,
                    end: DoctorAppointmentService.sameDayEnd(start: start, endTime: end), in: modelContext)
            case .create:
                try DoctorAppointmentService.save(item: item, appointment: appointment, start: start,
                    end: DoctorAppointmentService.sameDayEnd(start: start, endTime: end), calendarID: calendarID,
                    eventStore: eventStore, in: modelContext)
            case .existing:
                guard let selectedEvent else { throw CalendarSyncError.eventChanged }
                try DoctorAppointmentService.link(item: item, appointment: appointment, event: selectedEvent,
                    eventStore: eventStore, in: modelContext)
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }

    private func remove(deleteCalendarEvent: Bool) {
        guard let appointment else { return }
        do {
            try DoctorAppointmentService.cancel(appointment, deleteCalendarEvent: deleteCalendarEvent, eventStore: eventStore, in: modelContext)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
