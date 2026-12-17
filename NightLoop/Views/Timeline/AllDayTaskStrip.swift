import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AllDayTaskStrip: View {
    @Query private var completions: [CalendarEventCompletion]
    @Query private var tasks: [AllDayTask]
    let calendarEvents: [NightLoopCalendarEvent]
    let dragCalendarEvent: (NightLoopCalendarEvent) -> String
    let editCalendarEvent: (NightLoopCalendarEvent) -> Void
    let canEditCalendarEvent: (NightLoopCalendarEvent) -> Bool
    let edit: (AllDayTask) -> Void
    let drag: (AllDayTask) -> String
    let timedSource: ScheduledTaskOccurrence?
    let calendarSource: NightLoopCalendarEvent?
    let timedToken: UUID
    let dropTimed: (String, UUID) -> Void
    @State private var isTargeted = false

    init(date: Date, calendarEvents: [NightLoopCalendarEvent] = [],
         canEditCalendarEvent: @escaping (NightLoopCalendarEvent) -> Bool = { _ in false },
         dragCalendarEvent: @escaping (NightLoopCalendarEvent) -> String = { _ in "" },
         editCalendarEvent: @escaping (NightLoopCalendarEvent) -> Void = { _ in }, timedSource: ScheduledTaskOccurrence?, calendarSource: NightLoopCalendarEvent? = nil, timedToken: UUID, dropTimed: @escaping (String, UUID) -> Void,
         edit: @escaping (AllDayTask) -> Void, drag: @escaping (AllDayTask) -> String) {
        self.calendarEvents = calendarEvents.filter(\.isAllDay)
        let eventIDs = calendarEvents.filter(\.isAllDay).map(\.id)
        _completions = Query(filter: #Predicate<CalendarEventCompletion> { eventIDs.contains($0.eventID) })
        self.dragCalendarEvent = dragCalendarEvent
        self.editCalendarEvent = editCalendarEvent
        self.canEditCalendarEvent = canEditCalendarEvent
        self.edit = edit
        self.drag = drag
        self.calendarSource = calendarSource
        self.timedSource = timedSource
        self.timedToken = timedToken
        self.dropTimed = dropTimed
        let start = Calendar.autoupdatingCurrent.startOfDay(for: date)
        let end = Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: start) ?? start
        _tasks = Query(filter: #Predicate<AllDayTask> { $0.date >= start && $0.date < end }, sort: [SortDescriptor(\AllDayTask.title)])
    }

    private var dropID: String? { timedSource?.id ?? calendarSource.flatMap { $0.isAllDay ? nil : $0.id } }

    var body: some View {
        if !tasks.isEmpty || !calendarEvents.isEmpty || dropID != nil {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if tasks.isEmpty && calendarEvents.isEmpty {
                        Text("Drop here for all day").font(.caption)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(JournalPalette.paperInk)
                            .background(JournalPalette.cardOpaque, in: Capsule())
                    }
                    ForEach(calendarEvents) { event in
                        let completed = completions.contains { $0.eventID == event.id }
                        Button { editCalendarEvent(event) } label: {
                            Label(event.title, systemImage: completed ? "checkmark.circle.fill" : event.taskIcon ?? "calendar")
                                .strikethrough(completed)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
                                .background(JournalPalette.cardOpaque, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("All day: \(event.title), \(event.calendarTitle)")
                        .accessibilityValue(completed ? "Completed" : "Incomplete")
                        .onDrag {
                            guard canEditCalendarEvent(event) else { return NSItemProvider() }
                            return NSItemProvider(object: dragCalendarEvent(event) as NSString)
                        }
                        .help(canEditCalendarEvent(event) ? "Edit, mark done, or drag onto the timeline to schedule for 30 minutes" : "Mark done in HomeBase. Calendar editing is locked.")
                    }
                    ForEach(tasks) { task in
                        Button { edit(task) } label: {
                            Label(task.title, systemImage: task.iconName)
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .foregroundStyle(JournalPalette.paperInk)
                                .background(JournalPalette.cardOpaque, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("All day: \(task.title)")
                        .help("Click to edit, or drag onto the timeline to schedule")
                        .onDrag { NSItemProvider(object: drag(task) as NSString) }
                    }
                }
            }
            .scrollIndicators(.automatic)
            .frame(minHeight: 36)
            .overlay {
                if isTargeted && dropID != nil {
                    RoundedRectangle(cornerRadius: 18).stroke(JournalPalette.headerGold, lineWidth: 2)
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: [UTType.text], isTargeted: $isTargeted) { providers in
                guard let id = dropID, let provider = providers.first else { return false }
                let token = timedToken
                let expected = "\(token.uuidString):\(id)"
                provider.loadObject(ofClass: NSString.self) { value, error in
                    guard error == nil, let payload = value as? String, payload == expected else { return }
                    Task { @MainActor in dropTimed(id, token) }
                }
                return true
            }
            .accessibilityLabel("All-day tasks")
        }
    }
}
