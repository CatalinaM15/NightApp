import SwiftData
import SwiftUI

struct DailyCareView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var routines: [Routine]
    @Query private var groups: [DailyCareStepGroup]
    @Query private var schedules: [DailyStepSchedule]
    @Query private var routineDetails: [DailyRoutineDetails]
    @Query private var activityLinks: [DailyStepActivityLink]
    @Query(sort: \CardOption.sortOrder) private var options: [CardOption]
    @Query private var history: [SlotSelectionHistory]
    @Query private var choreOrders: [WeeklyChoreOrder]
    @Query private var maintenance: [MaintenanceItem]
    @Query private var closedDays: [ClosedDay]
    let date: Date
    @ObservedObject var undoCoordinator: CompletionUndoCoordinator
    /// Showing an earlier, still open day: only its checklist can change.
    var isReviewing = false
    var review: (Date?) -> Void = { _ in }
    @AppStorage("dismissedOpenDay") private var dismissedOpenDay = ""
    @State private var showsOpenDay = false
    @State private var hoversClosed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false
    @State private var expandedPeriods: Set<DailyCarePeriod> = []
    @State private var currentPeriod: DailyCarePeriod?
    @State private var selectedDetailStep: NightRoutineStep?
    @State private var showsEditor = false
    @State private var selectedCategory: RotatingCardCategory?
    @State private var selectedChore: MaintenanceItem?
    @State private var choreToUncheck: MaintenanceItem?
    @State private var errorMessage: String?

    private let linkedCategories: [RotatingCardCategory] = [.exercise, .bodyCare, .hobby]
    private var routine: Routine? { TodayCardsStore.routine(forSlot: 4, in: routines) }
    private var orderedSteps: [NightRoutineStep] { routine?.steps.sorted { $0.order < $1.order } ?? [] }
    private var visibleSteps: [NightRoutineStep] {
        orderedSteps.filter { DailyStepSchedule.includes($0.id, on: date, in: schedules) }
    }
    private var unplacedCategories: [RotatingCardCategory] {
        linkedCategories.filter { category in
            !visibleSteps.contains { DailyStepActivityLink.category(for: $0, in: activityLinks) == category }
        }
    }
    private var chores: [MaintenanceItem] { MaintenanceStore.chores(on: date, among: maintenance, orders: choreOrders) }
    private var completedCount: Int {
        visibleSteps.filter { stepIsComplete($0) }.count
    }
    private var resolutionID: String {
        "\(CivilDay(date: date).key)-\(options.map { "\($0.id):\($0.scheduledWeekdaysMask)" }.joined())"
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 6) {
                if isReviewing {
                    // A thin line under the title, so the header keeps its width.
                    HStack(spacing: 6) {
                        Text("Revisando \(date.formatted(.dateTime.weekday(.wide).day().locale(Locale(identifier: "es"))))")
                        Text("·")
                        Button("Volver a hoy") { review(nil) }.buttonStyle(.borderless)
                    }
                    .font(.callout).fontWeight(.regular).lineLimit(1)
                    .foregroundStyle(JournalPalette.plannerAccent)
                }
                if let routine {
                    let visiblePeriods = DailyCarePeriod.allCases.filter { period in
                        visibleSteps.contains { DailyCareStepGroup.period(for: $0.id, in: groups) == period }
                    }
                    ForEach(visiblePeriods) { period in
                        let steps = visibleSteps.filter { DailyCareStepGroup.period(for: $0.id, in: groups) == period }
                        if !steps.isEmpty {
                            let count = steps.filter { stepIsComplete($0) }.count
                            DisclosureGroup(isExpanded: periodExpansion(period)) {
                                VStack(alignment: .leading, spacing: 6) {
                                    ForEach(steps) { step in stepRow(step, in: routine) }
                                    if period == .night { closeDayControl }
                                }
                                .padding(.top, 6)
                            } label: {
                                HStack(spacing: 8) {
                                    Text(period.title).font(.subheadline.weight(.semibold))
                                    if period == currentPeriod && Calendar.autoupdatingCurrent.isDateInToday(date) {
                                        Text("Now").font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(JournalPalette.paperRule.opacity(0.25), in: Capsule())
                                    }
                                    Spacer()
                                    if count == steps.count {
                                        Label("Complete", systemImage: "checkmark.circle.fill")
                                            .foregroundStyle(JournalPalette.paperCompletion)
                                    }
                                }
                                .font(.caption)
                                .accessibilityValue("\(count) of \(steps.count) complete") // the count shows once, in the Daily header
                            }
                            .tint(JournalPalette.paperInk)
                            .disclosureGroupStyle(DailyDisclosureStyle(headerHeight: 32))
                        }
                    }
                    if !visiblePeriods.contains(.night) { closeDayControl } // never without a way to close
                } else {
                    Button("Set Up Daily") {
                        do {
                            try TodayCardsStore.bootstrap(in: modelContext)
                            showsEditor = true
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                if !isReviewing && (!unplacedCategories.isEmpty || !chores.isEmpty) {
                    Divider()
                    Text("For today").font(.subheadline.weight(.semibold))
                    ForEach(unplacedCategories) { category in activityRow(category) }
                    if !chores.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Chores").font(.subheadline.weight(.semibold))
                            ForEach(chores) { chore in choreRow(chore) }
                        }
                    }

                }
            }
            .padding(.top, 2)
        } label: {
            HStack {
                Label("Daily", systemImage: "heart.text.square").font(JournalTypography.sectionTitle)
                if !isReviewing, let yesterday = openYesterday {
                    openDayIcon(yesterday)
                }
                Spacer()
                if !visibleSteps.isEmpty {
                    JournalProgressBar(value: Double(completedCount) / Double(visibleSteps.count))
                        .frame(width: 64)
                        .accessibilityLabel("Daily progress")
                }
                Text(!visibleSteps.isEmpty && completedCount == visibleSteps.count
                     ? "Daily complete" : "\(completedCount) of \(visibleSteps.count) complete")
                    .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
            }
            .padding(.trailing, routine == nil ? 0 : 36)
            .contentShape(Rectangle())
        }
        .disclosureGroupStyle(DailyDisclosureStyle())
        .overlay(alignment: .topTrailing) {
            if routine != nil {
                editDailyButton.frame(height: 44)
            }
        }
        .padding(16)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: completedCount)
        .task(id: CivilDay(date: date).key) {
            if isReviewing { isExpanded = true }
            let today = Calendar.autoupdatingCurrent.isDateInToday(date)
            currentPeriod = today ? DailyCarePeriod.current(at: .now) : nil
            expandedPeriods = today ? Set([DailyCarePeriod.current(at: .now)]) : Set(DailyCarePeriod.allCases)
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now in
            currentPeriod = Calendar.autoupdatingCurrent.isDateInToday(date) ? DailyCarePeriod.current(at: now) : nil
        }
        .task(id: resolutionID) {
            guard !isReviewing else { return } // never create cards for a past day
            do {
                if let routine { try RoutineStore.ensureDailyExercise(routine, on: date, in: modelContext) }
                for category in linkedCategories {
                    _ = try TodayCardsStore.resolveSelection(category: category, on: date, options: options, history: history, in: modelContext)
                }
            } catch { errorMessage = error.localizedDescription }
        }
        .sheet(isPresented: $showsEditor) { editor }
        .sheet(item: $selectedDetailStep) { step in
            RoutineDetailsSheet(title: step.title, date: date,
                items: routineDetails.first { $0.stepID == step.id }?.titles(on: date) ?? [])
        }
        .sheet(item: $selectedChore) { chore in
            MaintenanceDetailView(item: chore, kind: MaintenanceKind(rawValue: chore.kind) ?? .chores, undoCoordinator: undoCoordinator)
        }
        .popover(item: $selectedCategory, arrowEdge: .bottom) { category in
            RotatingCardPicker(category: category, date: date, options: options, history: history) { option in
                do {
                    _ = try TodayCardsStore.choose(option, category: category, on: date, history: history, in: modelContext)
                    undoCoordinator.clear()
                    selectedCategory = nil
                } catch { errorMessage = error.localizedDescription }
            }
            .foregroundStyle(Color.primary)
            .background(.background)
        }
        .confirmationDialog("Clear this week's completions?", isPresented: Binding(
            get: { choreToUncheck != nil }, set: { if !$0 { choreToUncheck = nil } }
        ), titleVisibility: .visible, presenting: choreToUncheck) { chore in
            Button("Clear This Week", role: .destructive) { setChoreCompletion(false, chore: chore) }
            Button("Cancel", role: .cancel) { choreToUncheck = nil }
        } message: { chore in
            Text("\(chore.title) has multiple dates recorded this week. Unchecking removes those dates; earlier history is kept.")
        }
        .alert("Daily Could Not Be Updated", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    private var openYesterday: Date? {
        guard let day = DayClosingStore.openYesterday(now: date, closed: Set(closedDays.map(\.dayKey))),
              CivilDay(date: day).key != dismissedOpenDay else { return nil }
        return day
    }

    private func openDayIcon(_ day: Date) -> some View {
        Button("Ayer quedó abierto", systemImage: "exclamationmark.circle.fill") { showsOpenDay = true }
            .labelStyle(.iconOnly).buttonStyle(.borderless).foregroundStyle(.red)
            .help("Ayer quedó abierto")
            .popover(isPresented: $showsOpenDay, arrowEdge: .bottom) {
                let steps = orderedSteps.filter { DailyStepSchedule.includes($0.id, on: day, in: schedules) }
                OpenDayCard(day: day, done: steps.filter { stepIsComplete($0, on: day) }.count, total: steps.count,
                            review: { showsOpenDay = false; review(day) },
                            leave: { showsOpenDay = false; dismissedOpenDay = CivilDay(date: day).key })
            }
    }

    /// Small, like "Add step": closing means "what I didn't check, I didn't do".
    @ViewBuilder private var closeDayControl: some View {
        // Same columns as a step row: a 28-pt icon slot, then the text where step titles start.
        Group {
            if let closed = DayClosingStore.closed(date, in: closedDays) {
                HStack(spacing: 8) {
                    moonSlot
                    Text("Día cerrado · \(closed.closedAt.formatted(date: .omitted, time: .shortened))")
                    if hoversClosed { Button("Reabrir") { setClosed(false) }.buttonStyle(.borderless).underline() }
                }
                .onHover { hoversClosed = $0 }
            } else {
                Button { setClosed(true) } label: {
                    HStack(spacing: 8) { moonSlot; Text("Cerrar día") }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Lo que no marcaste cuenta como no hecho")
            }
        }
        .font(.callout)
        .foregroundStyle(JournalPalette.plannerAccent)
    }

    private var moonSlot: some View {
        Image(systemName: "moon").font(.system(size: 16)).frame(width: 28, height: 28).accessibilityHidden(true)
    }

    private func setClosed(_ closed: Bool) {
        do {
            if closed { try DayClosingStore.close(date, in: modelContext) }
            else { try DayClosingStore.reopen(date, in: modelContext) }
        } catch { errorMessage = error.localizedDescription }
    }

    private func periodExpansion(_ period: DailyCarePeriod) -> Binding<Bool> {
        Binding(get: { expandedPeriods.contains(period) }, set: { expanded in
            if expanded { expandedPeriods.insert(period) }
            else { expandedPeriods.remove(period) }
        })
    }

    private var editDailyButton: some View {
        Button("Edit Daily", systemImage: "pencil") { showsEditor = true }
            .labelStyle(.iconOnly)
            .buttonStyle(JournalIconButtonStyle())
            .help("Edit Daily")
    }

    @ViewBuilder private var editor: some View {
        if let routine {
            RoutineEditorView(
                title: "Edit Daily", initialTitle: "Daily", initialIcon: routine.iconName, initialIsGrouped: true,
                initialSteps: orderedSteps.map { step in
                    var schedule = DailyStepSchedule.draft(for: step.id, in: schedules)
                    schedule.details = routineDetails.first { $0.stepID == step.id }?.drafts ?? []
                    schedule.linkedCategory = DailyStepActivityLink.category(for: step, in: activityLinks)
                    return RoutineStepDraft(id: step.id, title: step.title, carePeriod: DailyCareStepGroup.period(for: step.id, in: groups),
                                            dailySchedule: schedule)
                },
                allowsTypeSelection: false, allowsTitleEditing: false, showsSchedule: false, showsCarePeriods: true
            ) { _, icon, _, _, steps in
                try RoutineStore.update(routine, title: "Daily", iconName: icon, steps: steps, in: modelContext)
                undoCoordinator.clear()
            }
        }
    }

    private func stepIsComplete(_ step: NightRoutineStep, on day: Date? = nil) -> Bool {
        if let category = DailyStepActivityLink.category(for: step, in: activityLinks) {
            return selection(for: category, on: day)?.completedAt != nil
        }
        return RoutineGroupCompletionStore.isComplete(step, on: day ?? date)
    }

    @ViewBuilder private func stepRow(_ step: NightRoutineStep, in routine: Routine) -> some View {
        if let category = DailyStepActivityLink.category(for: step, in: activityLinks) {
            VStack(alignment: .leading, spacing: 3) {
                activityRow(category, title: step.title)
                if let variation = DailyStepSchedule.variation(for: step.id, on: date, in: schedules) {
                    Text(variation).font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                }
            }
        } else {
            let completed = stepIsComplete(step)
            Group {
                if routineDetails.contains(where: { $0.stepID == step.id && !$0.titles.isEmpty }) {
                    HStack(spacing: 8) {
                        Toggle(isOn: Binding(get: { completed }, set: { setCompletion($0, for: step, in: routine) })) { EmptyView() }
                            .toggleStyle(JournalCompletionStyle(title: step.title))
                        Button { selectedDetailStep = step } label: {
                            habitLabel(step, showsDetailsArrow: true)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens routine details")
                    }
                } else {
                    Toggle(isOn: Binding(get: { completed }, set: { setCompletion($0, for: step, in: routine) })) {
                        habitLabel(step)
                    }
                    .toggleStyle(JournalCompletionStyle(title: step.title))
                }
            }
            .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
        }
    }

    private func habitLabel(_ step: NightRoutineStep, showsDetailsArrow: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(step.title)
                if showsDetailsArrow {
                    Image(systemName: "chevron.right").font(.caption)
                        .accessibilityHidden(true)
                }
            }
            if let variation = DailyStepSchedule.variation(for: step.id, on: date, in: schedules) {
                Text(variation).font(.caption)
            }
        }
    }

    private func selection(for category: RotatingCardCategory, on day: Date? = nil) -> SlotSelectionHistory? {
        history.first { $0.category == category.rawValue && Calendar.autoupdatingCurrent.isDate($0.date, inSameDayAs: day ?? date) }
    }

    private func activityRow(_ category: RotatingCardCategory, title: String? = nil) -> some View {
        let selected = selection(for: category)
        let completed = selected?.completedAt != nil
        return Toggle(isOn: Binding(
            get: { selected?.completedAt != nil },
            set: { completed in
                if let selected { setActivityCompletion(completed, selection: selected) }
                else { selectedCategory = category }
            }
        )) {
            HStack(spacing: 10) {
                Text(title ?? category.title).font(.body).frame(width: 100, alignment: .leading)
                    .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
                Button(selected?.optionName ?? "Choose activity") { selectedCategory = category }
                    .buttonStyle(.borderless)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .help("Choose or change \(category.title.lowercased())")
                    .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
            }
        }
        .toggleStyle(JournalCompletionStyle(title: title ?? category.title))
        .accessibilityLabel("\(title ?? category.title), \(selected?.optionName ?? "choose activity")")
    }

    private func choreRow(_ chore: MaintenanceItem) -> some View {
        let completed = chore.isRecordedThisWeek(on: date)
        return Toggle(isOn: Binding(
            get: { chore.isRecordedThisWeek(on: date) },
            set: { completed in
                let range = Calendar.autoupdatingCurrent.weekRange(containing: date)
                let count = chore.records.filter { record in range.map { $0.contains(record.date) } ?? false }.count
                if !completed && count > 1 { choreToUncheck = chore }
                else { setChoreCompletion(completed, chore: chore) }
            }
        )) {
            Button(chore.title) { selectedChore = chore }
                .buttonStyle(.borderless)
                .font(.body)
                .foregroundStyle(completed ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help("View chore details and history")
        }
        .toggleStyle(JournalCompletionStyle(title: chore.title))
        .accessibilityLabel(chore.title)
    }

    private func setChoreCompletion(_ completed: Bool, chore: MaintenanceItem) {
        do {
            let change = try MaintenanceStore.setWeeklyCompletion(completed, for: chore, on: date, in: modelContext)
            choreToUncheck = nil
            if change.removed.count > 1 {
                undoCoordinator.offer(message: completed ? "Completed \(chore.title)" : "Cleared \(chore.title)") {
                    do { try MaintenanceStore.undoWeeklyCompletion(change, for: chore, in: modelContext) }
                    catch { errorMessage = error.localizedDescription }
                }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    private func setActivityCompletion(_ completed: Bool, selection: SlotSelectionHistory) {
        do {
            if completed { try TodayCardsStore.complete(selection, in: modelContext) }
            else { try TodayCardsStore.undoCompletion(selection, in: modelContext) }

        } catch { errorMessage = error.localizedDescription }
    }

    private func setCompletion(_ completed: Bool, for step: NightRoutineStep, in routine: Routine) {
        do {
            let completionDate = date
            try updateCompletion(completed, for: step, in: routine, on: completionDate)
        } catch { errorMessage = error.localizedDescription }
    }

    private func updateCompletion(_ completed: Bool, for step: NightRoutineStep, in routine: Routine, on date: Date) throws {
        if completed { _ = try RoutineGroupCompletionStore.complete(step, in: routine, at: date, in: modelContext) }
        else { try RoutineGroupCompletionStore.uncomplete(step, in: routine, at: date, in: modelContext) }
    }
}

private struct DailyDisclosureStyle: DisclosureGroupStyle {
    var headerHeight: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                var transaction = Transaction(animation: nil)
                transaction.disablesAnimations = true
                withTransaction(transaction) { configuration.isExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .accessibilityHidden(true)
                    configuration.label
                }
                .frame(maxWidth: .infinity, minHeight: headerHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded {
                configuration.content
            }
        }
    }
}

private struct RoutineDetailsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let date: Date
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2.weight(.semibold))
            Text(date.formatted(.dateTime.weekday(.wide))).foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if items.isEmpty {
                        Text("No routine details for this day.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(items.enumerated()), id: \.offset) { _, title in
                        Text(title).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxHeight: 340)
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 400)
        .foregroundStyle(Color.primary)
        .background(.background)
    }
}
