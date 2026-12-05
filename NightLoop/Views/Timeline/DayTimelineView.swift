import AppKit
import EventKit
import SwiftData
import SwiftUI

struct DayTimelineView: View {
    let date: Date
    let refreshRevision: Int
    let undoCoordinator: CompletionUndoCoordinator
    @AppStorage("todayCalendarSelection") private var storedSelection = ""
    @StateObject private var calendar = TomorrowEventsViewModel()
    @Binding var selectedDate: Date?
    @State private var showsCalendars = false
    @State private var showsNewTask = false
    @State private var newTaskDraft: ScheduledTaskDraft?
    @State private var editingTask: ScheduledTaskOccurrence?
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
                        ))
                        .tint(JournalPalette.raised)
                    }
            }
            .font(.caption)
            .buttonStyle(.borderless)
            .tint(JournalPalette.ink)
            .padding(.horizontal, 16)

            PlannerWeekStrip(date: visibleDate, select: { selectedDate = $0 })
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
                undoCoordinator: undoCoordinator, schedules: taskSchedules, edit: { editingTask = $0 }, addTask: { draft in
                    newTaskDraft = draft
                    selectedDate = draft.startDate
                    showsNewTask = true
                })
            .foregroundStyle(JournalPalette.paperInk)
            .background(JournalPalette.cardOpaque, in: RoundedRectangle(cornerRadius: 24))
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).stroke(JournalPalette.timePickerCream.opacity(0.45), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.14), radius: 16, y: 8)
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
            ScheduledTaskEditorView(on: visibleDate, initialDraft: newTaskDraft) { draft, _ in
                let task = try ScheduledTaskStore.save(draft, in: context)
                selectedDate = task.startDate
            }
        }
        .sheet(item: $editingTask) { occurrence in
            ScheduledTaskEditorView(on: visibleDate, task: occurrence.task, initialDraft: occurrence.draft,
                isRecurring: occurrence.isRecurring, save: { draft, scope in
                    try ScheduledTaskRecurrenceStore.update(occurrence, draft: draft, scope: scope, in: context)
                    selectedDate = draft.startDate
                }, delete: { scope in
                    try ScheduledTaskRecurrenceStore.delete(occurrence, scope: scope, in: context)
                })
        }
        .task(id: "\(CivilDay(date: visibleDate).key)-\(storedSelection)-\(refreshRevision)") { await refresh() }
        .onChange(of: visibleDate) { _, _ in resumedAt = .now }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in Task { await refresh() } }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in resume() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in resume() }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in resume() }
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
