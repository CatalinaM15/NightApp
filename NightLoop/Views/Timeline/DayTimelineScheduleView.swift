import SwiftData
import SwiftUI

struct DayTimelineScheduleView: View {
    let date: Date
    let events: [NightLoopCalendarEvent]
    let resumedAt: Date
    let undoCoordinator: CompletionUndoCoordinator
    let schedules: [ScheduledTaskSchedule]
    let edit: (ScheduledTaskOccurrence) -> Void
    let addTask: (ScheduledTaskDraft) -> Void
    @Query private var tasks: [ScheduledTask]
    @Query private var records: [ScheduledTaskOccurrenceRecord]
    @Environment(\.modelContext) private var context
    @State private var draggedTask: ScheduledTaskOccurrence?
    @State private var dragToken = UUID()
    @State private var dropProposal: ScheduledTaskDropProposal?
    @State private var pendingMove: ScheduledTaskDropProposal?
    @State private var confirmsMoveScope = false
    @State private var errorMessage: String?

    init(date: Date, events: [NightLoopCalendarEvent], resumedAt: Date,
         undoCoordinator: CompletionUndoCoordinator, schedules: [ScheduledTaskSchedule], edit: @escaping (ScheduledTaskOccurrence) -> Void,
         addTask: @escaping (ScheduledTaskDraft) -> Void) {
        self.date = date
        self.events = events
        self.resumedAt = resumedAt
        self.undoCoordinator = undoCoordinator
        self.schedules = schedules
        self.edit = edit
        self.addTask = addTask
        _tasks = Query(ScheduledTaskRecurrenceStore.taskDescriptor(on: date, schedules: schedules))
        _records = Query(ScheduledTaskRecurrenceStore.recordDescriptor(on: date))
    }

    private var occurrences: [ScheduledTaskOccurrence] {
        ScheduledTaskRecurrence.occurrences(tasks: tasks, schedules: schedules, records: records, on: date)
    }

    var body: some View {
        TimelineView(.everyMinute) { clock in
            let now = max(clock.date, resumedAt)
            let dayOccurrences = occurrences
            let occurrenceByID = Dictionary(uniqueKeysWithValues: dayOccurrences.map { ($0.id, $0) })
            let items = DayTimelineItem.occurrences(dayOccurrences) + DayTimelineItem.appointments(events)
            let segments = DayTimelineLayout.segments(for: items, on: date)
            let groups = DayTimelineLayout.groups(in: segments)
            let target = groups.first { $0.range.contains(resumedAt) }
            if segments.allSatisfy({ $0.item == nil }) {
                DayTimelineEmptyState(date: date, now: now)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(groups.filter { $0.range.isVisible(at: now) }) { group in
                                if group.isOverlapping {
                                    DayTimelineOverlapGroup(group: group, now: now) { segment in
                                        activityRow(segment, now: now, occurrenceByID: occurrenceByID, showsTrack: false,
                                                    showsInlineIcon: group.segments.count > 3)
                                            .modifier(TimelineRescheduleTarget(source: draggedTask, token: dragToken, segment: segment,
                                                date: date, items: items, proposal: $dropProposal, accept: receiveDrop))
                                    }
                                    .id(group.id)
                                } else if let segment = group.segments.first {
                                    Group {
                                        if segment.item != nil {
                                            activityRow(segment, now: now, occurrenceByID: occurrenceByID)
                                        } else {
                                            DayTimelineGapRow(segment: segment, now: now, addTask: addTask)
                                        }
                                    }
                                    .modifier(TimelineRescheduleTarget(source: draggedTask, token: dragToken, segment: segment,
                                        date: date, items: items, proposal: $dropProposal, accept: receiveDrop))
                                    .id(group.id)
                                }
                            }
                        }
                        .backgroundPreferenceValue(TimelineBubbleBoundsKey.self) { anchors in
                            GeometryReader { geometry in
                                let bubbles = anchors.values.map { geometry[$0] }
                                if let top = bubbles.map(\.minY).min(),
                                   let bottom = bubbles.map(\.maxY).max(),
                                   let axis = bubbles.map(\.minX).min().map({ $0 + 23 }) {
                                    Rectangle()
                                        .fill(JournalPalette.paperRule.opacity(0.55))
                                        .frame(width: 2, height: bottom - top)
                                        .position(x: axis, y: (top + bottom) / 2)
                                }
                            }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .padding(.bottom, 80)
                    }
                    .task(id: "\(CivilDay(date: date).key)-\(segments.map(\.id).joined(separator: ","))-\(target?.id ?? "")") {
                        if let target {
                            proxy.scrollTo(target.id, anchor: UnitPoint(x: 0.5, y: target.range.progress(at: resumedAt)))
                        }
                    }
                }
            }
        }
        .confirmationDialog("Reschedule…", isPresented: $confirmsMoveScope) {
            Button("Just this occurrence") { move(.occurrence) }
            Button("This and future occurrences") { move(.future) }
            Button("Cancel", role: .cancel) { pendingMove = nil }
        } message: {
            if let pendingMove { Text("Move to \(pendingMove.startDate.formatted(date: .omitted, time: .shortened)). Duration stays unchanged.") }
        }
        .alert("Task Could Not Be Updated", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(errorMessage ?? "Please try again.") }
    }

    @ViewBuilder private func activityRow(_ segment: DayTimelineSegment, now: Date,
                                          occurrenceByID: [String: ScheduledTaskOccurrence], showsTrack: Bool = true,
                                          showsInlineIcon: Bool = false) -> some View {
        if let item = segment.item {
            if let task = item.occurrenceID.flatMap({ occurrenceByID[$0] }) {
                DayTimelineActivityRow(segment: segment, item: item, now: now,
                    completion: Binding(get: { task.isCompleted }, set: { setCompleted($0, task: task) }),
                    edit: { edit(task) }, showsTrack: showsTrack, showsInlineIcon: showsInlineIcon)
                    .onDrag {
                        draggedTask = task
                        dragToken = UUID()
                        dropProposal = nil
                        return NSItemProvider(object: "\(dragToken.uuidString):\(task.id)" as NSString)
                    }
                    .accessibilityAction(named: Text("Reschedule")) { edit(task) }
            } else {
                DayTimelineActivityRow(segment: segment, item: item, now: now, showsTrack: showsTrack, showsInlineIcon: showsInlineIcon)
            }
        }
    }

    private func receiveDrop(_ id: String, _ start: Date) {
        draggedTask = nil
        dropProposal = nil
        guard let task = occurrences.first(where: { $0.id == id }), task.draft.startDate != start else { return }
        pendingMove = ScheduledTaskDropProposal(occurrenceID: id, targetID: "", startDate: start)
        if task.isRecurring { confirmsMoveScope = true }
        else { move(.occurrence) }
    }

    private func move(_ scope: ScheduledTaskEditScope) {
        guard let pendingMove, let task = occurrences.first(where: { $0.id == pendingMove.occurrenceID }) else { return }
        self.pendingMove = nil
        do {
            let undo = try ScheduledTaskRecurrenceStore.reschedule(task, to: pendingMove.startDate, scope: scope, in: context)
            undoCoordinator.offer(message: "Task moved to \(pendingMove.startDate.formatted(date: .omitted, time: .shortened))") {
                do { try undo() } catch { errorMessage = error.localizedDescription }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func setCompleted(_ value: Bool, task: ScheduledTaskOccurrence) {
        let previous = task.completedAt
        do {
            try ScheduledTaskRecurrenceStore.setCompleted(value, for: task, in: context)
            undoCoordinator.offer(message: value ? "Task completed" : "Task reopened") {
                guard task.task.modelContext != nil else { return }
                do { try ScheduledTaskRecurrenceStore.setCompleted(previous != nil, for: task, at: previous ?? .now, in: context) }
                catch { errorMessage = error.localizedDescription }
            }
        } catch { errorMessage = error.localizedDescription }
    }
}
