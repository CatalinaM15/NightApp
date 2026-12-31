import EventKit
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
    @Query private var baseSteps: [DailyBaseStep]
    @Query private var waterDays: [WaterDay]
    @Query private var habitLinks: [HabitPlanLink]
    @Query private var closedDays: [ClosedDay]
    let date: Date
    @ObservedObject var undoCoordinator: CompletionUndoCoordinator
    /// Showing an earlier, still open day: only its checklist can change.
    var isReviewing = false
    var review: (Date?) -> Void = { _ in }
    @AppStorage("dismissedOpenDay") private var dismissedOpenDay = ""
    @State private var showsOpenDay = false
    @State private var reminderTick = 0
    @State private var hoversClosed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = true
    @State private var selectedDetailStep: NightRoutineStep?
    @State private var showsEditor = false
    @State private var selectedCategory: RotatingCardCategory?
    @State private var errorMessage: String?

    private let linkedCategories: [RotatingCardCategory] = [.exercise, .bodyCare, .hobby]
    private var routine: Routine? { TodayCardsStore.routine(forSlot: 4, in: routines) }
    private var orderedSteps: [NightRoutineStep] { routine?.steps.sorted { $0.order < $1.order } ?? [] }
    private var visibleSteps: [NightRoutineStep] {
        orderedSteps.filter { DailyStepSchedule.includes($0.id, on: date, in: schedules) }
    }
    /// The visible steps of one fixed place: two for medicine and skincare, one for prep and water.
    private func baseHalves(_ kind: DailyBaseSlot.Kind, in steps: [NightRoutineStep]? = nil) -> [(slot: DailyBaseSlot, step: NightRoutineStep)] {
        let steps = steps ?? visibleSteps
        return DailyBaseSlot.allCases.filter { $0.kind == kind }.compactMap { slot in
            guard let link = baseSteps.first(where: { $0.slot == slot.rawValue }),
                  let step = steps.first(where: { $0.id == link.stepID }) else { return nil }
            return (slot, step)
        }
    }
    private var exerciseStep: NightRoutineStep? {
        visibleSteps.first { DailyStepActivityLink.category(for: $0, in: activityLinks) == .exercise }
    }
    private var baseIDs: Set<UUID> {
        Set(baseSteps.map(\.stepID)).union(exerciseStep.map { [$0.id] } ?? [])
    }
    /// Second row: habits that advanced from "Creando" (in Daily, no longer on trial).
    private var advancedSteps: [NightRoutineStep] {
        let advanced = Set(habitLinks.filter { $0.trialStartDate == nil }.map(\.stepID))
        return visibleSteps.filter { advanced.contains($0.id) && !baseIDs.contains($0.id)
            && DailyStepActivityLink.category(for: $0, in: activityLinks) == nil }
    }
    private var otherSteps: [NightRoutineStep] {
        let shown = baseIDs.union(advancedSteps.map(\.id))
        return visibleSteps.filter { !shown.contains($0.id) }
    }
    /// What the header counts: one per circle and one per remaining row.
    private var progress: [Bool] {
        var done = DailyBaseSlot.Kind.allCases.compactMap { kind -> Bool? in
            let halves = baseHalves(kind)
            return halves.isEmpty ? nil : halves.allSatisfy { stepIsComplete($0.step) }
        }
        done += ((exerciseStep.map { [$0] } ?? []) + advancedSteps + otherSteps).map { stepIsComplete($0) }
        return done
    }
    private var pendingCount: Int { progress.filter { !$0 }.count }
    /// The card's circles and rows by name, for the Reminders list. Medicine and skincare are two halves, so one reminder each.
    private func reminderItems(for steps: [NightRoutineStep]) -> [DailyReminderSync.Item] {
        var items: [DailyReminderSync.Item] = []
        for (kind, name) in [(DailyBaseSlot.Kind.medicine, "Medicina"), (.skincare, "Skincare")] {
            items += baseHalves(kind, in: steps).map {
                .init(title: "\(name) \($0.slot.period == .morning ? "mañana" : "noche")", done: stepIsComplete($0.step))
            }
        }
        if let prep = baseHalves(.prep, in: steps).first?.step {
            items.append(.init(title: "Preparar mañana", done: stepIsComplete(prep)))
        }
        if let water = baseHalves(.water, in: steps).first?.step {
            items.append(.init(title: "Agua", done: glasses(water), total: DailyBaseStore.waterGoal))
        }
        let exercise = steps.first { DailyStepActivityLink.category(for: $0, in: activityLinks) == .exercise }
        if let exercise { items.append(.init(title: ExerciseReminderSync.title, done: stepIsComplete(exercise))) }
        let taken = Set(baseSteps.map(\.stepID)).union(exercise.map { [$0.id] } ?? [])
        items += steps.filter { !taken.contains($0.id) }.map { .init(title: $0.title, done: stepIsComplete($0)) }
        return items
    }
    /// Once the day is closed, what tomorrow will ask for, so the phone has it without opening HomeBase.
    private var tomorrowItems: [DailyReminderSync.Item] {
        guard DayClosingStore.closed(date, in: closedDays) != nil,
              let tomorrow = Calendar.autoupdatingCurrent.date(byAdding: .day, value: 1, to: date) else { return [] }
        return reminderItems(for: orderedSteps.filter { DailyStepSchedule.includes($0.id, on: tomorrow, in: schedules) })
    }
    private struct ReminderState: Equatable {
        let day: String
        let items: [DailyReminderSync.Item]
        let tomorrow: [DailyReminderSync.Item]
        let tick: Int
    }
    private var reminderState: ReminderState {
        .init(day: CivilDay(date: date).key, items: reminderItems(for: visibleSteps), tomorrow: tomorrowItems, tick: reminderTick)
    }

    private func syncReminders(_ state: ReminderState) {
        guard !isReviewing else { return }
        Task {
            do { try await DailyReminderSync.sync(state.items, tomorrow: state.tomorrow, on: date, apply: applyReminder) }
            catch { errorMessage = error.localizedDescription }
        }
    }

    /// A tick or untick made on the phone, by the name the list uses.
    private func applyReminder(_ title: String, _ done: Int) {
        guard let routine else { return }
        for (kind, name) in [(DailyBaseSlot.Kind.medicine, "Medicina"), (.skincare, "Skincare"), (.prep, "Preparar mañana")] {
            for half in baseHalves(kind) {
                let halfName = kind == .prep ? name : "\(name) \(half.slot.period == .morning ? "mañana" : "noche")"
                if halfName == title { return setCompletion(done > 0, for: half.step, in: routine) }
            }
        }
        if title == "Agua", let water = baseHalves(.water).first?.step {
            do { try DailyBaseStore.setWater(done, step: water, in: routine, on: date, context: modelContext) }
            catch { errorMessage = error.localizedDescription }
            return
        }
        let exercise = title == ExerciseReminderSync.title ? exerciseStep : nil
        guard let step = exercise ?? (advancedSteps + otherSteps).first(where: { $0.title == title }) else { return }
        guard let category = DailyStepActivityLink.category(for: step, in: activityLinks) else {
            return setCompletion(done > 0, for: step, in: routine)
        }
        if let selected = selection(for: category) { setActivityCompletion(done > 0, selection: selected) }
        else if done > 0, category == .exercise {
            do { try ExerciseReminderSync.apply([.now], in: modelContext) }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private var resolutionID: String {
        "\(CivilDay(date: date).key)-\(orderedSteps.count)-\(options.map { "\($0.id):\($0.scheduledWeekdaysMask)" }.joined())"
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 2) {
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
                    habitCircles(in: routine)
                    ForEach(otherSteps) { step in stepRow(step, in: routine) }
                    closeDayControl
                } else {
                    Button("Set Up Daily") {
                        do {
                            try TodayCardsStore.bootstrap(in: modelContext)
                            showsEditor = true
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Text("Daily").font(JournalTypography.sectionTitle)
                if !isReviewing, let yesterday = openYesterday {
                    openDayIcon(yesterday)
                }
                Spacer()
                Text(pendingCount == 0 && !visibleSteps.isEmpty ? "Día completo" : "\(pendingCount) por hacer")
                    .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
            }
            .padding(.trailing, routine == nil ? 0 : 36)
            .contentShape(Rectangle())
        }
        .disclosureGroupStyle(DailyDisclosureStyle(headerHeight: 32))
        .overlay(alignment: .topTrailing) {
            if routine != nil {
                editDailyButton.frame(height: 32)
            }
        }
        .padding(12)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: pendingCount)
        .task(id: CivilDay(date: date).key) {
            if isReviewing { isExpanded = true }
        }
        .task(id: resolutionID) {
            guard !isReviewing else { return } // never create cards for a past day
            do {
                if let routine {
                    try RoutineStore.ensureDailyExercise(routine, on: date, in: modelContext)
                    try DailyBaseStore.ensure(routine, on: date, in: modelContext)
                }
                for category in linkedCategories {
                    _ = try TodayCardsStore.resolveSelection(category: category, on: date, options: options, history: history, in: modelContext)
                }
            } catch { errorMessage = error.localizedDescription }
        }
        .task { await syncExercise() }
        .onChange(of: reminderState, initial: true) { _, state in syncReminders(state) }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            Task { await syncExercise() }
            reminderTick += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await syncExercise() }
            reminderTick += 1
        }
        .sheet(isPresented: $showsEditor) { editor }
        .sheet(item: $selectedDetailStep) { step in
            RoutineDetailsSheet(title: step.title, date: date,
                items: routineDetails.first { $0.stepID == step.id }?.titles(on: date) ?? [])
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
        .alert("Daily Could Not Be Updated", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    private func syncExercise() async {
        guard !ModelContainerFactory.isTesting else { return }
        let dates = await ExerciseReminderSync.completionDates()
        do { try ExerciseReminderSync.apply(dates, in: modelContext) }
        catch { errorMessage = error.localizedDescription }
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

    /// Closing means "what I didn't check, I didn't do".
    @ViewBuilder private var closeDayControl: some View {
        if let closed = DayClosingStore.closed(date, in: closedDays) {
            HStack(spacing: 8) {
                Image(systemName: "moon").accessibilityHidden(true)
                Text("Día cerrado · \(closed.closedAt.formatted(date: .omitted, time: .shortened))")
                if hoversClosed { Button("Reabrir") { setClosed(false) }.buttonStyle(.borderless).underline() }
            }
            .modifier(CloseDayCapsule(filled: true))
            .onHover { hoversClosed = $0 }
        } else {
            Button { setClosed(true) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "moon").accessibilityHidden(true)
                    Text("Cerrar día")
                }
                .modifier(CloseDayCapsule(filled: !progress.isEmpty && pendingCount == 0))
            }
            .buttonStyle(.plain)
            .help("Lo que no marcaste cuenta como no hecho")
        }
    }

    private func setClosed(_ closed: Bool) {
        do {
            if closed { try DayClosingStore.close(date, in: modelContext) }
            else { try DayClosingStore.reopen(date, in: modelContext) }
        } catch { errorMessage = error.localizedDescription }
    }

    private func habitCircles(in routine: Routine) -> some View {
        // Five equal columns: the minimum day always fits on one line.
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .top), count: 5)
        return VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                halvesTile("Medicina", symbol: "pills", kind: .medicine, in: routine)
                halvesTile("Skincare", symbol: "sparkles", kind: .skincare, in: routine)
                if let prep = baseHalves(.prep).first?.step { stepTile(prep, "Prep", symbol: "text.book.closed", in: routine) }
                if let exerciseStep { exerciseTile(exerciseStep) }
                if let water = baseHalves(.water).first?.step { waterTile(water, in: routine) }
            }
            if !advancedSteps.isEmpty {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(advancedSteps) { step in stepTile(step, step.title, symbol: "leaf", in: routine) }
                }
                .padding(.top, 4)
            }
        }
        .padding(.vertical, 2)
    }

    private func stepTile(_ step: NightRoutineStep, _ title: String, symbol: String, in routine: Routine) -> some View {
        let done = stepIsComplete(step)
        return DailyHabitTile(title: title, symbol: symbol, progress: done ? 1 : 0) {
            setCompletion(!done, for: step, in: routine)
        }
    }

    /// Left half is the morning, right half the night. A click marks what is due; when both are done it clears them.
    @ViewBuilder private func halvesTile(_ title: String, symbol: String, kind: DailyBaseSlot.Kind, in routine: Routine) -> some View {
        let halves = baseHalves(kind)
        if !halves.isEmpty {
            let pending = halves.filter { !stepIsComplete($0.step) }
            let morningDone = !pending.contains { $0.slot.period == .morning }
            DailyHabitTile(title: title, symbol: symbol,
                           detail: pending.count == 1 && halves.count == 2 ? (morningDone ? "falta noche" : "falta mañana") : "",
                           progress: Double(halves.count - pending.count) / Double(halves.count),
                           start: .degrees(morningDone ? 90 : -90)) {
                if pending.isEmpty { halves.forEach { setCompletion(false, for: $0.step, in: routine) } }
                else {
                    let night = DailyCarePeriod.current(at: .now) == .night
                    let due = pending.first { ($0.slot.period == .night) == night } ?? pending[0]
                    setCompletion(true, for: due.step, in: routine)
                }
            }
            .contextMenu {
                ForEach(halves, id: \.slot) { half in
                    Toggle(half.slot.period.title, isOn: Binding(get: { stepIsComplete(half.step) },
                                                                set: { setCompletion($0, for: half.step, in: routine) }))
                }
            }
        }
    }

    private func exerciseTile(_ step: NightRoutineStep) -> some View {
        let selected = selection(for: .exercise)
        let done = selected?.completedAt != nil
        return DailyHabitTile(title: "Ejercicio", symbol: "dumbbell", progress: done ? 1 : 0) {
            if let selected { setActivityCompletion(!done, selection: selected) }
            else { selectedCategory = .exercise }
        }
        .contextMenu { Button("Elegir actividad…") { selectedCategory = .exercise } }
    }

    private func glasses(_ step: NightRoutineStep) -> Int {
        let stored = waterDays.first { $0.dayKey == CivilDay(date: date).key }?.glasses ?? 0
        return stepIsComplete(step) ? DailyBaseStore.waterGoal : min(stored, DailyBaseStore.waterGoal - 1)
    }

    private func waterTile(_ step: NightRoutineStep, in routine: Routine) -> some View {
        let goal = DailyBaseStore.waterGoal
        let glasses = glasses(step)
        func set(_ count: Int) {
            do { try DailyBaseStore.setWater(count, step: step, in: routine, on: date, context: modelContext) }
            catch { errorMessage = error.localizedDescription }
        }
        return DailyHabitTile(title: "Agua", symbol: "drop", detail: "\(glasses) de \(goal)",
                              progress: Double(glasses) / Double(goal)) { set(glasses + 1) }
            .contextMenu { Button("Quitar un vaso") { set(glasses - 1) }.disabled(glasses == 0) }
            .accessibilityAction(named: "Quitar un vaso") { set(glasses - 1) }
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

private struct CloseDayCapsule: ViewModifier {
    let filled: Bool

    func body(content: Content) -> some View {
        content
            .font(.callout.weight(.semibold))
            .foregroundStyle(filled ? JournalPalette.ink : JournalPalette.plannerAccent)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(JournalPalette.plannerAccent.opacity(filled ? 1 : 0.15), in: Capsule())
            .contentShape(Capsule())
            .padding(.top, 8)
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
