import SwiftData
import SwiftUI

struct CalendarEventEditorView: View {
    @Environment(\.modelContext) private var context
    @Query private var completions: [CalendarEventCompletion]
    let schedule: ((Date, Date) throws -> Void)?
    @State private var scheduling = false
    let event: NightLoopCalendarEvent
    let save: (String, Date, Date, Bool, ScheduledTaskEditScope) throws -> Void
    let delete: (ScheduledTaskEditScope) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CalendarEditingPolicy.storageKey) private var storedPolicy = ""
    @State private var isAllDay: Bool
    @State private var title: String
    @State private var confirmsSaveScope = false
    @State private var confirmsDeletion = false
    @State private var start: Date
    @State private var end: Date
    @State private var errorMessage: String?

    init(event: NightLoopCalendarEvent, schedule: ((Date, Date) throws -> Void)? = nil, save: @escaping (String, Date, Date, Bool, ScheduledTaskEditScope) throws -> Void, delete: @escaping (ScheduledTaskEditScope) throws -> Void) {
        self.schedule = schedule
        self.event = event
        let eventID = event.id
        _completions = Query(filter: #Predicate<CalendarEventCompletion> { $0.eventID == eventID })
        self.save = save
        self.delete = delete
        _isAllDay = State(initialValue: event.isAllDay)
        _title = State(initialValue: event.title)
        _start = State(initialValue: event.startDate)
        _end = State(initialValue: event.endDate)
    }

    private var canEdit: Bool {
        CalendarEditingPolicy(storedValue: storedPolicy).allowsEditing(event.calendarID, writable: event.isWritable)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Edit Calendar Event").font(JournalTypography.sectionTitle)
            PlannerTextField(title: "Title", prompt: "Event title", text: $title)
                .disabled(!canEdit || scheduling)
            HStack {
                Label(event.calendarTitle, systemImage: "calendar")
                    .foregroundStyle(JournalPalette.calendarAccent(for: event.calendarID))
                Spacer()
                if event.isAllDay {
                    Toggle("Done", isOn: Binding(
                        get: { !completions.isEmpty },
                        set: { completed in
                            do {
                                try CalendarEventCompletionStore.setCompleted(completed, eventID: event.id, in: context)
                                errorMessage = nil
                            } catch { errorMessage = error.localizedDescription }
                        }
                    ))
                        .fixedSize()
                }
            }
            if event.isAllDay {
                Text("Completion is saved immediately in HomeBase only.")
                    .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
            }
            if event.isAllDay && schedule != nil && !scheduling {
                Button("Set a Time", systemImage: "clock") {
                    start = Calendar.autoupdatingCurrent.date(bySettingHour: 9, minute: 0, second: 0, of: start) ?? start
                    end = start.addingTimeInterval(event.timelineDragDuration)
                    title = event.title
                    scheduling = true
                }
                .disabled(!canEdit)
            }
            if !event.isAllDay {
                Toggle("All day", isOn: $isAllDay)
                    .disabled(!canEdit)
                    .onChange(of: isAllDay) { _, allDay in
                        if allDay, let range = try? CalendarSyncService.allDayRange(start: start, end: end) {
                            start = range.start
                            end = range.end
                        } else if !allDay {
                            start = event.startDate
                            end = event.endDate
                        }
                    }
            }
            if scheduling {
                Text("Schedules only this occurrence in your calendar.")
                    .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
            }
            DatePicker("Starts", selection: $start, displayedComponents: isAllDay && !scheduling ? .date : [.date, .hourAndMinute])
                .disabled(!canEdit)
            DatePicker("Ends", selection: $end, displayedComponents: isAllDay && !scheduling ? .date : [.date, .hourAndMinute])
                .disabled(!canEdit)
            Text("Changes are saved to your calendar and reflected in the timeline.")
                .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
            if !canEdit { Text(event.isAllDay ? "Calendar editing is locked. You can still mark this event done in HomeBase." : "This calendar is locked.").foregroundStyle(JournalPalette.plannerAccent) }
            if let errorMessage { Text(errorMessage).foregroundStyle(JournalPalette.plannerAccent) }
            HStack {
                Button(event.isAllDay ? "Close" : "Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Delete", role: .destructive) { confirmsDeletion = true }.disabled(!canEdit)
                Spacer()
                Button("Save") {
                    if event.isRecurring && !scheduling { confirmsSaveScope = true }
                    else { persist(.occurrence) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canEdit || end <= start || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (title == event.title && start == event.startDate && end == event.endDate && isAllDay == event.isAllDay))
            }
        }
        .padding(24).frame(width: 420)
        .foregroundStyle(JournalPalette.paperInk)
        .background(JournalPalette.plannerSheet)
        .tint(JournalPalette.plannerAccent)
        .confirmationDialog("Apply changes to…", isPresented: $confirmsSaveScope) {
            Button("Just this occurrence") { persist(.occurrence) }
            Button("This and future occurrences") { persist(.future) }
        }
        .confirmationDialog("Delete from Calendar and the timeline?", isPresented: $confirmsDeletion) {
            Button(event.isRecurring ? "Just this occurrence" : "Delete Event", role: .destructive) { remove(.occurrence) }
            if event.isRecurring {
                Button("This and future occurrences", role: .destructive) { remove(.future) }
            }
        }
    }

    private func persist(_ scope: ScheduledTaskEditScope) {
        do {
            if scheduling, let schedule { try schedule(start, end) }
            else { try save(title, start, end, isAllDay, scope) }
            dismiss()
        }
        catch { errorMessage = error.localizedDescription }
    }

    private func remove(_ scope: ScheduledTaskEditScope) {
        do { try delete(scope); dismiss() }
        catch { errorMessage = error.localizedDescription }
    }
}
