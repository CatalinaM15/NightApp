import EventKit
import SwiftUI

struct ScheduledTaskEditorView: View {
    private let saveToCalendar: ((ScheduledTaskDraft, Bool, String, EKEventStore) throws -> Void)?
    @State private var addToCalendar = false
    @State private var calendarID = ""
    @State private var calendars: [EKCalendar] = []
    @State private var eventStore = EKEventStore()
    @State private var loadingCalendars = false
    let heading: String
    let save: (ScheduledTaskDraft, ScheduledTaskEditScope) throws -> Void
    let delete: ((ScheduledTaskEditScope) throws -> Void)?
    let isRecurring: Bool
    private var saveAllDay: ((String, String, Date) throws -> Void)?
    private var editingAllDay: Bool
    @State private var allDay: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ScheduledTaskDraft
    @State private var durationText: String
    @State private var isTimeValid = true
    @State private var errorMessage: String?
    @State private var confirmsDeletion = false
    @State private var confirmsSaveScope = false
    @State private var pendingDraft: ScheduledTaskDraft?
    @State private var repeatChoice: Int

    init(on date: Date, task: ScheduledTask? = nil, initialDraft: ScheduledTaskDraft? = nil, isRecurring: Bool = false, allDayTask: AllDayTask? = nil, saveAllDay: ((String, String, Date) throws -> Void)? = nil, saveToCalendar: ((ScheduledTaskDraft, Bool, String, EKEventStore) throws -> Void)? = nil, save: @escaping (ScheduledTaskDraft, ScheduledTaskEditScope) throws -> Void, delete: ((ScheduledTaskEditScope) throws -> Void)? = nil) {
        heading = task == nil && allDayTask == nil ? "New Task" : "Edit Task"
        self.saveToCalendar = saveToCalendar
        self.saveAllDay = saveAllDay
        editingAllDay = allDayTask != nil
        _allDay = State(initialValue: allDayTask != nil)
        self.save = save
        self.delete = delete
        self.isRecurring = isRecurring
        var initial = initialDraft ?? task.map(ScheduledTaskDraft.init(task:)) ?? ScheduledTaskDraft(on: date)
        if let allDayTask {
            initial.title = allDayTask.title
            initial.iconName = allDayTask.iconName
        }
        _repeatChoice = State(initialValue: [0, 31, 127].contains(initial.repeatWeekdaysMask) ? initial.repeatWeekdaysMask : -1)
        _draft = State(initialValue: initial)
        _durationText = State(initialValue: String(initial.durationMinutes))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(heading).font(.title2.weight(.semibold))
                Text("Make a little space in your day.").font(.subheadline).foregroundStyle(JournalPalette.paperSecondaryInk)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PlannerTextField(title: "Task title", prompt: "What would you like to do?", text: $draft.title)
                    if saveAllDay != nil {
                        Toggle("All day", isOn: $allDay)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        PlannerDatePickerField(title: "Date", components: .date, date: $draft.startDate)
                        if !allDay { PlannerTimePickerField(date: $draft.startDate, isValid: $isTimeValid) }
                    }
                    if !allDay {
                    PlannerTextField(title: "Duration · minutes", prompt: "30", text: $durationText)
                    HStack(spacing: 8) {
                        ForEach([15, 30, 45, 60, 120], id: \.self) { minutes in
                            Button { durationText = String(minutes) } label: {
                                Text(minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h")
                                    .font(.caption.weight(.medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(Int(durationText) == minutes ? JournalPalette.plannerCream : JournalPalette.paperInk)
                                    .background(Int(durationText) == minutes ? JournalPalette.plannerAccent : JournalPalette.plannerCream, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(minutes) minutes")
                            .accessibilityAddTraits(Int(durationText) == minutes ? .isSelected : [])
                        }
                    }
                    Text("1–1,440 minutes. Tasks may continue past midnight.")
                        .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                    Picker("Repeat", selection: $repeatChoice) {
                        Text("Never").tag(0)
                        Text("Every day").tag(127)
                        Text("Weekdays").tag(31)
                        Text("Selected days").tag(-1)
                    }
                    .onChange(of: repeatChoice) { _, value in
                        if value >= 0 { draft.repeatWeekdaysMask = value }
                        else if draft.repeatWeekdaysMask == 0 {
                            draft.repeatWeekdaysMask = RoutineWeekday(calendarWeekday: Calendar.autoupdatingCurrent.component(.weekday, from: draft.startDate))?.bit ?? 1
                        }
                    }
                    if repeatChoice == -1 {
                        HStack(spacing: 5) {
                            ForEach(RoutineWeekday.allCases) { day in
                                Button {
                                    draft.repeatWeekdaysMask = RoutineSchedule.toggling(day, in: draft.repeatWeekdaysMask)
                                } label: {
                                    Text(day.shortName).font(.caption2)
                                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                                        .foregroundStyle(RoutineSchedule.contains(day, in: draft.repeatWeekdaysMask) ? JournalPalette.timePickerCream : JournalPalette.paperInk)
                                        .background(RoutineSchedule.contains(day, in: draft.repeatWeekdaysMask) ? JournalPalette.plannerAccent : JournalPalette.plannerCream, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(day.fullName)
                                .accessibilityAddTraits(RoutineSchedule.contains(day, in: draft.repeatWeekdaysMask) ? .isSelected : [])
                            }
                        }
                        if draft.repeatWeekdaysMask == 0 { Text("Choose at least one day.").font(.caption) }
                    }
                    }
                    if saveToCalendar != nil {
                        Toggle("Add to Calendar", isOn: $addToCalendar)
                        if addToCalendar && isRecurring {
                            Text("Only this occurrence moves to Calendar. The other occurrences stay in HomeBase.")
                                .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                        }
                        if addToCalendar {
                            Picker("Calendar", selection: $calendarID) {
                                Text("Choose a calendar").tag("")
                                ForEach(calendars, id: \.calendarIdentifier) { calendar in
                                    Text("\(calendar.title) · \(calendar.source.title)").tag(calendar.calendarIdentifier)
                                }
                            }
                            if loadingCalendars { ProgressView().controlSize(.small) }
                            Text("Saved as a calendar event and shown in the timeline. Changes stay in sync; editing follows your calendar lock settings.")
                                .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                        }
                    }
                    Text("Choose an icon").font(.subheadline.weight(.semibold))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                        ForEach(ScheduledTaskIcon.allCases) { icon in
                            let selected = draft.iconName == icon.rawValue
                            Button { draft.iconName = icon.rawValue } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: icon.rawValue).font(.title3).frame(height: 24)
                                    Text(icon.title).font(.caption2).lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, minHeight: 58)
                                .foregroundStyle(selected ? JournalPalette.plannerAccent : JournalPalette.paperSecondaryInk)
                                .background(JournalPalette.plannerCream, in: RoundedRectangle(cornerRadius: 12))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(selected ? JournalPalette.plannerAccent : JournalPalette.plannerBorder, lineWidth: selected ? 2 : 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(icon.title)
                            .accessibilityValue(selected ? "Selected" : "Not selected")
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    if let errorMessage {
                        Text(errorMessage).font(.caption).foregroundStyle(JournalPalette.plannerAccent)
                            .accessibilityAddTraits(.updatesFrequently)
                    }
                }
                .padding(2)
                .padding(.bottom, 80)
            }
            .frame(minHeight: 300, idealHeight: 430, maxHeight: 480)
            HStack {
                if delete != nil {
                    Button("Delete", role: .destructive) { confirmsDeletion = true }
                        .buttonStyle(.plain)
                        .foregroundStyle(JournalPalette.plannerAccent)
                        .confirmationDialog("Delete this task?", isPresented: $confirmsDeletion) {
                            if isRecurring {
                                Button("Just this occurrence", role: .destructive) { performDelete(.occurrence) }
                                Button("This and future occurrences", role: .destructive) { performDelete(.future) }
                            } else {
                                Button("Delete Task", role: .destructive) { performDelete(.occurrence) }
                            }
                        } message: { Text(editingAllDay ? "This removes the all-day task." : "This removes the task and its completion status.") }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    .buttonStyle(PlannerPillButtonStyle())
                Button("Save", action: performSave).keyboardShortcut(.defaultAction)
                    .buttonStyle(PlannerPillButtonStyle(prominent: true))
                    .confirmationDialog("Apply changes to…", isPresented: $confirmsSaveScope) {
                        Button("Just this occurrence") { persist(.occurrence) }
                        Button("This and future occurrences") { persist(.future) }
                    } message: { Text("Repeat-day changes apply only to this and future occurrences.") }
                    .disabled((addToCalendar && (loadingCalendars || !calendars.contains { $0.calendarIdentifier == calendarID })) || (!allDay && ((repeatChoice == -1 && draft.repeatWeekdaysMask == 0) || !isTimeValid)) || draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 440)
        .foregroundStyle(JournalPalette.paperInk)
        .background(JournalPalette.plannerSheet)
        .tint(JournalPalette.plannerAccent)
        .task(id: addToCalendar) {
            guard addToCalendar else { return }
            loadingCalendars = true
            defer { loadingCalendars = false }
            do {
                let service = CalendarSyncService(eventStore: eventStore)
                if service.permissionState != .fullAccess {
                    guard try await service.requestFullAccess() else { throw CalendarSyncError.accessUnavailable }
                }
                calendars = service.availableCalendars().filter(\.allowsContentModifications)
                if calendars.isEmpty { errorMessage = "No writable calendars are available." }
            } catch { errorMessage = error.localizedDescription }
        }
    }

    private func performSave() {
        do {
            if addToCalendar, let saveToCalendar {
                var updated = draft
                if allDay { updated.repeatWeekdaysMask = 0 }
                else {
                    guard let minutes = Int(durationText.trimmingCharacters(in: .whitespaces)) else { throw ScheduledTaskError.invalidDuration }
                    updated.durationMinutes = minutes
                }
                try saveToCalendar(updated.validated(), allDay, calendarID, eventStore)
                dismiss()
                return
            }
            if allDay, let saveAllDay {
                try saveAllDay(draft.title, draft.iconName, draft.startDate)
                dismiss()
                return
            }
            var updated = draft
            guard let minutes = Int(durationText.trimmingCharacters(in: .whitespaces)) else { throw ScheduledTaskError.invalidDuration }
            updated.durationMinutes = minutes
            pendingDraft = try updated.validated()
            if isRecurring { confirmsSaveScope = true }
            else { persist(.future) }
        } catch { errorMessage = error.localizedDescription }
    }

    private func persist(_ scope: ScheduledTaskEditScope) {
        guard let pendingDraft else { return }
        do { try save(pendingDraft, scope); dismiss() }
        catch { errorMessage = error.localizedDescription }
    }

    private func performDelete(_ scope: ScheduledTaskEditScope) {
        do { try delete?(scope); dismiss() }
        catch { errorMessage = error.localizedDescription }
    }
}
