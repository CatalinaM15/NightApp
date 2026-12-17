import AppKit
import EventKit
import SwiftData
import SwiftUI

struct DayTimelineView: View {
    let date: Date
    let refreshRevision: Int
    let undoCoordinator: CompletionUndoCoordinator
    @AppStorage("timelineCalendarSelection") private var storedSelection = ""
    @StateObject private var calendar = TomorrowEventsViewModel()
    @Binding var selectedDate: Date?
    @Binding var taskToAdd: Date?
    @State private var showsCalendars = false
    @State private var showsNewTask = false
    @State private var newTaskDraft: ScheduledTaskDraft?
    @State private var editingTask: ScheduledTaskOccurrence?
    @State private var editingAllDayCalendarEvent: NightLoopCalendarEvent?
    @AppStorage(CalendarEditingPolicy.storageKey) private var storedEditingPolicy = ""
    @State private var editingAllDayTask: AllDayTask?
    @State private var draggedAllDayTask: AllDayTask?
    @State private var allDayDragToken = UUID()
    @State private var draggedCalendarEvent: NightLoopCalendarEvent?
    @State private var draggedTimedTask: ScheduledTaskOccurrence?
    @State private var timedDragToken = UUID()
    @State private var conversionError: String?
    @Query private var taskSchedules: [ScheduledTaskSchedule]
    @Environment(\.modelContext) private var context
    @State private var resumedAt = Date.now
    @Environment(\.openSettings) private var openSettings

    private var visibleDate: Date { selectedDate ?? date }
    private var selection: CalendarSelection { CalendarSelection(storedValue: storedSelection) }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Previous Week", systemImage: "chevron.left") { moveDay(-7) }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 28, minHeight: 28)
                    .contentShape(Rectangle())
                Text(visibleDate.formatted(.dateTime.month(.wide).year())).font(.subheadline.weight(.medium))
                Button("Next Week", systemImage: "chevron.right") { moveDay(7) }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 28, minHeight: 28)
                    .contentShape(Rectangle())
                Spacer(minLength: 0)
                Button("Today") { selectedDate = nil; resumedAt = .now }
                if calendar.isLoading { ProgressView().controlSize(.small) }
                Button("Choose Calendars", systemImage: "line.3.horizontal.decrease.circle") { showsCalendars = true }
                    .labelStyle(.iconOnly)
                    .disabled(calendar.permissionState != .fullAccess)
                    .popover(isPresented: $showsCalendars) {
                        CalendarSelectionView(calendars: calendar.calendars, selection: Binding(
                            get: { selection }, set: { storedSelection = $0.storedValue }
                        ), showsEditingControls: true)
                        .tint(JournalPalette.raised)
                    }
            }
            .font(.caption)
            .buttonStyle(.borderless)
            .tint(JournalPalette.ink)
            .padding(.horizontal, 16)

            PlannerWeekStrip(date: visibleDate, select: { selectedDate = $0 })
                .padding(.horizontal, 16)
            AllDayTaskStrip(date: visibleDate, calendarEvents: calendar.events, canEditCalendarEvent: { event in
                CalendarEditingPolicy(storedValue: storedEditingPolicy).allowsEditing(event.calendarID, writable: event.isWritable)
            }, dragCalendarEvent: { event in
                draggedAllDayTask = nil
                draggedTimedTask = nil
                draggedCalendarEvent = event
                timedDragToken = UUID()
                return "\(timedDragToken.uuidString):\(event.id)"
            }, editCalendarEvent: { editingAllDayCalendarEvent = $0 }, timedSource: draggedTimedTask, calendarSource: draggedCalendarEvent, timedToken: timedDragToken, dropTimed: { id, token in
                guard token == timedDragToken else { return }
                if let event = draggedCalendarEvent, event.id == id, !event.isAllDay {
                    draggedCalendarEvent = nil
                    do {
                        try CalendarSyncService(eventStore: EKEventStore()).update(event, title: event.title,
                            start: event.startDate, end: event.endDate, scope: .occurrence, isAllDay: true, in: context)
                        Task { await refresh() }
                    } catch { conversionError = error.localizedDescription }
                    return
                }
                guard let occurrence = draggedTimedTask, occurrence.id == id else { return }
                draggedTimedTask = nil
                draggedAllDayTask = nil
                var draft = occurrence.draft
                draft.startDate = visibleDate
                do { _ = try AllDayTaskStore.makeAllDay(occurrence, draft: draft, in: context) }
                catch { conversionError = error.localizedDescription }
            }, edit: { draggedAllDayTask = nil; draggedTimedTask = nil; editingAllDayTask = $0 }, drag: { task in
                draggedTimedTask = nil
                draggedAllDayTask = task
                allDayDragToken = UUID()
                return "\(allDayDragToken.uuidString):\(task.id.uuidString)"
            })
                .padding(.horizontal, 16)
            if calendar.permissionState == .fullAccess && !selection.includesAll {
                if selection.identifiers.isEmpty {
                    Text("No calendars selected. Choose calendars above to show appointments.")
                        .font(.caption).foregroundStyle(JournalPalette.timePickerCream.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
                } else if !selection.identifiers.isSubset(of: Set(calendar.calendars.map(\.calendarIdentifier))) && !calendar.isLoading {
                    Text("Some selected calendars are unavailable. Review your selection above.")
                        .font(.caption).foregroundStyle(JournalPalette.timePickerCream.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
                }
            }
            if let error = calendar.errorMessage {
                HStack {
                    Text(error).font(.caption)
                    Button("Try Again") { Task { await refresh() } }
                        .tint(JournalPalette.ink)
                }
                .padding(.horizontal, 16)
            }
            if calendar.permissionState != .fullAccess {
                HStack {
                    Text("Calendar appointments are not connected.").font(.caption)
                        .foregroundStyle(JournalPalette.timePickerCream.opacity(0.75))
                    Spacer(minLength: 8)
                    Button("Settings") { openSettings() }
                        .buttonStyle(.plain)
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .foregroundStyle(JournalPalette.timePickerCream)
                        .background(JournalPalette.timePickerCream.opacity(0.12), in: Capsule())
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
            }
            DayTimelineScheduleView(date: visibleDate, events: calendar.events, resumedAt: resumedAt,
                undoCoordinator: undoCoordinator, schedules: taskSchedules, draggedAllDayTask: $draggedAllDayTask,
                allDayDragToken: allDayDragToken, draggedTask: $draggedTimedTask, draggedCalendarEvent: $draggedCalendarEvent, dragToken: $timedDragToken,
                edit: { draggedTimedTask = nil; editingTask = $0 }, addTask: { draft in
                    newTaskDraft = draft
                    selectedDate = draft.startDate
                    showsNewTask = true
                })
            .foregroundStyle(JournalPalette.paperInk)
            .background(JournalPalette.cardOpaque, in: RoundedRectangle(cornerRadius: 24))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).stroke(JournalPalette.timePickerCream.opacity(0.45), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.08), radius: 8, y: 4)
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 16)
        .overlay(alignment: .bottomTrailing) {
            Button { newTaskDraft = nil; showsNewTask = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(JournalPalette.plannerCream)
                    .frame(width: 56, height: 56)
                    .background(JournalPalette.plannerAccent, in: Circle())
                    .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add Task")
            .accessibilityIdentifier("add-timeline-task")
            .help("Add Task")
            .padding(.trailing, 24)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showsNewTask) {
            ScheduledTaskEditorView(on: visibleDate, initialDraft: newTaskDraft, saveAllDay: { title, icon, day in
                _ = try AllDayTaskStore.save(title: title, iconName: icon, date: day, in: context)
                selectedDate = day
            }, saveToCalendar: { draft, allDay, calendarID, eventStore in
                try addToCalendar(draft: draft, allDay: allDay, calendarID: calendarID, eventStore: eventStore)
            }) { draft, _ in
                let task = try ScheduledTaskStore.save(draft, in: context)
                selectedDate = task.startDate
            }
        }
        .sheet(item: $editingTask) { occurrence in
            ScheduledTaskEditorView(on: visibleDate, task: occurrence.task, initialDraft: occurrence.draft,
                isRecurring: occurrence.isRecurring, saveAllDay: { title, icon, date in
                    var draft = occurrence.draft
                    draft.title = title; draft.iconName = icon; draft.startDate = date
                    _ = try AllDayTaskStore.makeAllDay(occurrence, draft: draft, in: context)
                    selectedDate = date
                }, saveToCalendar: { draft, allDay, calendarID, eventStore in
                    var exported = draft
                    if occurrence.isRecurring { exported.repeatWeekdaysMask = 0 }
                    try addToCalendar(draft: exported, allDay: allDay, calendarID: calendarID, eventStore: eventStore) { event in
                        try TimelineCalendarTask.stageReplacement(of: occurrence, with: event, in: context)
                    }
                }, save: { draft, scope in
                    try ScheduledTaskRecurrenceStore.update(occurrence, draft: draft, scope: scope, in: context)
                    selectedDate = draft.startDate
                }, delete: { scope in
                    try ScheduledTaskRecurrenceStore.delete(occurrence, scope: scope, in: context)
                })
        }
        .sheet(item: $editingAllDayCalendarEvent) { event in
            CalendarEventEditorView(event: event, schedule: { start, end in
                try CalendarSyncService(eventStore: EKEventStore()).scheduleAllDay(event, start: start, end: end, in: context)
                Task { await refresh() }
            }) { title, start, end, isAllDay, scope in
                try CalendarSyncService(eventStore: EKEventStore()).update(event, title: title, start: start, end: end, scope: scope, isAllDay: isAllDay, in: context)
                Task { await refresh() }
            } delete: { scope in
                try CalendarSyncService(eventStore: EKEventStore()).delete(event, scope: scope)
                Task { await refresh() }
            }
        }
        .sheet(item: $editingAllDayTask) { task in
            ScheduledTaskEditorView(on: task.date, allDayTask: task, saveAllDay: { title, icon, day in
                _ = try AllDayTaskStore.save(title: title, iconName: icon, date: day, updating: task, in: context)
                selectedDate = day
            }, saveToCalendar: { draft, allDay, calendarID, eventStore in
                try addToCalendar(draft: draft, allDay: allDay, calendarID: calendarID, eventStore: eventStore) { _ in
                    guard task.modelContext === context, !task.isDeleted else { throw ScheduledTaskError.scheduleChanged }
                    context.delete(task)
                }
            }, save: { draft, _ in
                let saved = try AllDayTaskStore.schedule(task, draft: draft, in: context)
                selectedDate = saved.startDate
            }, delete: { _ in try AllDayTaskStore.delete(task, in: context) })
        }
        .task(id: "\(CivilDay(date: visibleDate).key)-\(storedSelection)-\(refreshRevision)") { await refresh() }
        .onChange(of: visibleDate) { _, _ in resumedAt = .now; draggedAllDayTask = nil; draggedTimedTask = nil; draggedCalendarEvent = nil }
        .alert("Task Could Not Be Converted", isPresented: Binding(get: { conversionError != nil }, set: { if !$0 { conversionError = nil } })) {
            Button("OK", role: .cancel) { }
        } message: { Text(conversionError ?? "Please try again.") }
        .task(id: taskToAdd) {
            guard let start = taskToAdd else { return }
            newTaskDraft = ScheduledTaskDraft(startingAt: start)
            showsNewTask = true
            taskToAdd = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: .calendarAccessDidChange)) { _ in Task { await refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in Task { await refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in resume() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in resume() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in resume() }
    }

    private func addToCalendar(draft: ScheduledTaskDraft, allDay: Bool, calendarID: String, eventStore: EKEventStore,
                               replacingLocalTask: ((EKEvent) throws -> Void)? = nil) throws {
        try TimelineCalendarTask.save(draft: draft, allDay: allDay, calendarID: calendarID, eventStore: eventStore) { event in
            guard let replacingLocalTask else { return }
            try context.transaction {
                try replacingLocalTask(event)
                try context.save()
            }
        }
        if !selection.includesAll {
            var updated = selection
            updated.identifiers.insert(calendarID)
            storedSelection = updated.storedValue
        }
        selectedDate = draft.startDate
        Task { await refresh() }
    }

    private func moveDay(_ offset: Int) {
        selectedDate = Calendar.autoupdatingCurrent.date(byAdding: .day, value: offset, to: visibleDate)
    }

    private func resume() {
        resumedAt = .now
        Task { await refresh() }
    }

    private func refresh() async {
        await calendar.refresh(for: visibleDate, selection: selection)
    }
}
