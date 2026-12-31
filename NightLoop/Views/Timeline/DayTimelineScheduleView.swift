import EventKit
import SwiftData
import SwiftUI

struct DayTimelineScheduleView: View {
    let date: Date
    let events: [NightLoopCalendarEvent]
    let resumedAt: Date
    let undoCoordinator: CompletionUndoCoordinator
    let schedules: [ScheduledTaskSchedule]
    @Binding var draggedAllDayTask: AllDayTask?
    let allDayDragToken: UUID
    let edit: (ScheduledTaskOccurrence) -> Void
    let addTask: (ScheduledTaskDraft) -> Void
    @Query private var tasks: [ScheduledTask]
    @Query private var records: [ScheduledTaskOccurrenceRecord]
    @Query private var calendarCompletions: [CalendarEventCompletion]
    @Environment(\.modelContext) private var context
    @Binding var draggedTask: ScheduledTaskOccurrence?
    @Binding var dragToken: UUID
    @State private var dropProposal: ScheduledTaskDropProposal?
    @State private var pendingMove: ScheduledTaskDropProposal?
    @State private var confirmsMoveScope = false
    @State private var errorMessage: String?
    @State private var earlier: TimelinePastCompletion?
    @AppStorage("timelineCalendarSelection") private var storedSelection = ""
    @Binding var draggedCalendarEvent: NightLoopCalendarEvent?
    @State private var editingCalendarEvent: NightLoopCalendarEvent?
    @AppStorage(CalendarEditingPolicy.storageKey) private var storedPolicy = ""

    private func canEdit(_ event: NightLoopCalendarEvent) -> Bool {
        CalendarEditingPolicy(storedValue: storedPolicy).allowsEditing(event.calendarID, writable: event.isWritable)
    }

    init(date: Date, events: [NightLoopCalendarEvent], resumedAt: Date,
         undoCoordinator: CompletionUndoCoordinator, schedules: [ScheduledTaskSchedule], draggedAllDayTask: Binding<AllDayTask?>,
         allDayDragToken: UUID, draggedTask: Binding<ScheduledTaskOccurrence?>, draggedCalendarEvent: Binding<NightLoopCalendarEvent?>, dragToken: Binding<UUID>, edit: @escaping (ScheduledTaskOccurrence) -> Void,
         addTask: @escaping (ScheduledTaskDraft) -> Void) {
        self.date = date
        self.events = events
        self.resumedAt = resumedAt
        self.undoCoordinator = undoCoordinator
        self.schedules = schedules
        _draggedAllDayTask = draggedAllDayTask
        self.allDayDragToken = allDayDragToken
        _draggedTask = draggedTask
        _draggedCalendarEvent = draggedCalendarEvent
        _dragToken = dragToken
        self.edit = edit
        self.addTask = addTask
        _tasks = Query(ScheduledTaskRecurrenceStore.taskDescriptor(on: date, schedules: schedules))
        _records = Query(ScheduledTaskRecurrenceStore.recordDescriptor(on: date))
        let eventIDs = events.map(\.id)
        _calendarCompletions = Query(filter: #Predicate<CalendarEventCompletion> { eventIDs.contains($0.eventID) })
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
            let isDragging = draggedAllDayTask != nil || draggedTask != nil || draggedCalendarEvent != nil
            let schedulingAllDay = draggedAllDayTask != nil || draggedCalendarEvent?.isAllDay == true
            let segments = items.isEmpty && schedulingAllDay
                ? DayTimelineLayout.emptyHourSegments(on: date) : DayTimelineLayout.segments(for: items, on: date)
            let groups = DayTimelineLayout.groups(in: segments)
            let sharedEndBoundaries = DayTimelineLayout.sharedEndBoundaryIDs(in: groups)
            let visibleGroups = groups.filter { $0.range.isVisible(at: now) || isDragging }
            let target = visibleGroups.first { $0.range.contains(resumedAt) }
            VStack(spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    Button("Complete Earlier", systemImage: "checkmark.circle") {
                        findEarlier()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .tint(JournalPalette.paperInk)
                    .disabled(isDragging)
                    .help("Complete unfinished tasks and calendar appointments from the last 30 days")
                    .accessibilityIdentifier("complete-earlier-timeline-items")
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                if segments.allSatisfy({ $0.item == nil }) && !schedulingAllDay {
                    DayTimelineEmptyState(date: date, now: now)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(visibleGroups) { group in
                                    let showsEndTime = !sharedEndBoundaries.contains(group.id)
                                    if group.isOverlapping {
                                        DayTimelineOverlapGroup(group: group, now: now, showsEndTime: showsEndTime) { segment in
                                            activityRow(segment, now: now, occurrenceByID: occurrenceByID, showsTrack: false,
                                                        showsInlineIcon: group.segments.count > 3)
                                                .modifier(TimelineRescheduleTarget(source: draggedAllDayTask == nil ? draggedTask : nil, allDaySource: draggedAllDayTask, calendarSource: draggedCalendarEvent,
                                                    token: draggedAllDayTask == nil ? dragToken : allDayDragToken, segment: segment,
                                                    date: date, items: items, proposal: $dropProposal, accept: receiveDrop))
                                        }
                                        .id(group.id)
                                    } else if let segment = group.segments.first {
                                        Group {
                                            if segment.item != nil {
                                                activityRow(segment, now: now, occurrenceByID: occurrenceByID, showsEndTime: showsEndTime)
                                            } else {
                                                DayTimelineGapRow(segment: segment, now: now, addTask: addTask)
                                            }
                                        }
                                        .modifier(TimelineRescheduleTarget(source: draggedAllDayTask == nil ? draggedTask : nil, allDaySource: draggedAllDayTask, calendarSource: draggedCalendarEvent,
                                            token: draggedAllDayTask == nil ? dragToken : allDayDragToken, segment: segment,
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
        }
        .confirmationDialog(earlier.map { $0.count == 0 ? "Nothing left from earlier days" : "Complete \($0.count) earlier items?" } ?? "",
                            isPresented: Binding(get: { earlier != nil }, set: { if !$0 { earlier = nil } }),
                            titleVisibility: .visible, presenting: earlier) { found in
            if found.count > 0 { Button("Complete \(found.count)") { completeEarlier(found) } }
            Button(found.count > 0 ? "Cancel" : "OK", role: .cancel) { earlier = nil }
        } message: { _ in Text("Unfinished tasks and appointments from the last 30 days.") }
        .confirmationDialog("Reschedule…", isPresented: $confirmsMoveScope) {
            Button("Just this occurrence") { move(.occurrence) }
            Button("This and future occurrences") { move(.future) }
            Button("Cancel", role: .cancel) { pendingMove = nil }
        } message: {
            if let pendingMove { Text("Move to \(pendingMove.startDate.formatted(date: .omitted, time: .shortened)). Duration stays unchanged.") }
        }
        .sheet(item: $editingCalendarEvent) { event in
            CalendarEventEditorView(event: event) { title, start, end, isAllDay, scope in
                try CalendarSyncService(eventStore: EKEventStore()).update(event, title: title, start: start, end: end, scope: scope, isAllDay: isAllDay, in: context)
            } delete: { scope in
                try CalendarSyncService(eventStore: EKEventStore()).delete(event, scope: scope)
            }
        }
        .onChange(of: date) { _, _ in draggedCalendarEvent = nil; dropProposal = nil }
        .onChange(of: storedPolicy) { _, _ in draggedCalendarEvent = nil; dropProposal = nil }
        .onChange(of: draggedAllDayTask?.id) { _, id in if id != nil { draggedCalendarEvent = nil } }
        .onChange(of: draggedTask?.id) { _, id in if id != nil { draggedCalendarEvent = nil } }
        .alert("Item Could Not Be Updated", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(errorMessage ?? "Please try again.") }
    }

    @ViewBuilder private func activityRow(_ segment: DayTimelineSegment, now: Date,
                                          occurrenceByID: [String: ScheduledTaskOccurrence], showsEndTime: Bool = true, showsTrack: Bool = true,
                                          showsInlineIcon: Bool = false) -> some View {
        if let item = segment.item {
            if let task = item.occurrenceID.flatMap({ occurrenceByID[$0] }) {
                DayTimelineActivityRow(segment: segment, item: item, now: now,
                    completion: Binding(get: { task.isCompleted }, set: { setCompleted($0, task: task) }),
                    edit: { edit(task) }, showsEndTime: showsEndTime, showsTrack: showsTrack, showsInlineIcon: showsInlineIcon)
                    .onDrag {
                        draggedCalendarEvent = nil
                        draggedAllDayTask = nil
                        draggedTask = task
                        dragToken = UUID()
                        dropProposal = nil
                        return NSItemProvider(object: "\(dragToken.uuidString):\(task.id)" as NSString)
                    }
                    .accessibilityAction(named: Text("Reschedule")) { edit(task) }
            } else {
                DayTimelineActivityRow(segment: segment, item: item, now: now,
                    completion: Binding(get: { calendarCompletions.contains { $0.eventID == item.id } },
                                        set: { setCalendarCompleted($0, item: item) }),
                    edit: events.first(where: { $0.id == item.id && canEdit($0) }).map { event in
                        { editingCalendarEvent = event }
                    }, showsEndTime: showsEndTime, showsTrack: showsTrack, showsInlineIcon: showsInlineIcon)
                    .onDrag {
                        guard let event = events.first(where: { $0.id == item.id }), canEdit(event) else { return NSItemProvider() }
                        draggedTask = nil
                        draggedAllDayTask = nil
                        draggedCalendarEvent = event
                        dragToken = UUID()
                        dropProposal = nil
                        return NSItemProvider(object: "\(dragToken.uuidString):\(event.id)" as NSString)
                    }
                    .help(events.first(where: { $0.id == item.id }).map { canEdit($0) } == true
                        ? "Click to change times, or drag to move this event" : "Calendar editing locked. Unlock in Choose Calendars.")
            }
        }
    }

    private func receiveDrop(_ id: String, _ start: Date) {
        if let event = draggedCalendarEvent, event.id == id {
            draggedCalendarEvent = nil
            dropProposal = nil
            guard event.isAllDay || event.startDate != start else { return }
            do {
                let service = CalendarSyncService(eventStore: EKEventStore())
                let end = start.addingTimeInterval(event.timelineDragDuration)
                if event.isAllDay {
                    try service.scheduleAllDay(event, start: start, end: end, in: context)
                } else {
                    try service.reschedule(event, start: start, end: end)
                }
            } catch { errorMessage = error.localizedDescription }
            return
        }
        if let allDay = draggedAllDayTask, allDay.id.uuidString == id {
            draggedAllDayTask = nil
            draggedTask = nil
            dropProposal = nil
            var draft = ScheduledTaskDraft(startingAt: start)
            draft.title = allDay.title
            draft.iconName = allDay.iconName
            do { _ = try AllDayTaskStore.schedule(allDay, draft: draft, in: context) }
            catch { errorMessage = error.localizedDescription }
            return
        }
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

    /// Fetched on click: walking 30 days is too much for the once-a-minute refresh.
    private func findEarlier() {
        do {
            let source = CalendarSyncService(eventStore: EKEventStore())
            let selection = CalendarSelection(storedValue: storedSelection)
            earlier = TimelinePastCompletion.earlier(viewing: date, now: .now,
                tasks: try context.fetch(FetchDescriptor<ScheduledTask>()),
                schedules: schedules,
                records: try context.fetch(FetchDescriptor<ScheduledTaskOccurrenceRecord>()),
                completedEventIDs: Set(try context.fetch(FetchDescriptor<CalendarEventCompletion>()).map(\.eventID)),
                // Without calendar access there are no appointments to complete.
                events: { (try? source.fetchEvents(on: $0, selection: selection)) ?? [] })
        } catch { errorMessage = error.localizedDescription }
    }

    private func completeEarlier(_ completion: TimelinePastCompletion) {
        guard completion.count > 0 else { return }
        do {
            let undo = try completion.complete(in: context)
            undoCoordinator.offer(message: "Completed \(completion.count) earlier items") {
                do { try undo() } catch { errorMessage = error.localizedDescription }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func setCompleted(_ value: Bool, task: ScheduledTaskOccurrence) {
        do {
            try ScheduledTaskRecurrenceStore.setCompleted(value, for: task, in: context)
        } catch { errorMessage = error.localizedDescription }
    }

    private func setCalendarCompleted(_ value: Bool, item: DayTimelineItem) {
        do {
            try CalendarEventCompletionStore.setCompleted(value, eventID: item.id, in: context)
        } catch { errorMessage = error.localizedDescription }
    }
}
