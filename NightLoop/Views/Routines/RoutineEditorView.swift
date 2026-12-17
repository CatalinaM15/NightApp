import SwiftUI

struct RoutineEditorView: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    let initialTitle: String
    let initialIcon: String
    let allowsTypeSelection: Bool
    let allowsTitleEditing: Bool
    let showsSchedule: Bool
    let showsCarePeriods: Bool
    let save: (String, String, Int, Bool, [RoutineStepDraft]) throws -> Void

    let saveExperimentPeriod: ((Date, Int) throws -> Void)?
    @State private var experimentStart: Date
    @State private var experimentDuration: Int
    @State private var durationChoice: Int

    @State private var routineTitle: String
    @State private var iconName: String
    @State private var scheduledWeekdaysMask: Int
    @State private var isGrouped: Bool
    @State private var stepDrafts: [RoutineStepDraft]
    @State private var editingScheduleFor: RoutineStepDraft?
    @State private var errorMessage: String?

    private let icons = ["moon.stars", "paintbrush.pointed", "shower", "figure.run", "dumbbell", "camera", "video","sparkles"]

    init(
        title: String,
        initialTitle: String = "",
        initialIcon: String = "moon.stars",
        initialScheduledWeekdaysMask: Int = RoutineSchedule.allDaysMask,
        initialIsGrouped: Bool = false,
        initialSteps: [RoutineStepDraft] = [],
        allowsTypeSelection: Bool = true,
        allowsTitleEditing: Bool = true,
        showsSchedule: Bool = true,
        showsCarePeriods: Bool = false,
        experimentStart: Date = .now,
        experimentDuration: Int = 30,
        saveExperimentPeriod: ((Date, Int) throws -> Void)? = nil,
        save: @escaping (String, String, Int, Bool, [RoutineStepDraft]) throws -> Void
    ) {
        self.title = title
        self.initialTitle = initialTitle
        self.initialIcon = initialIcon
        self.allowsTypeSelection = allowsTypeSelection
        self.allowsTitleEditing = allowsTitleEditing
        self.showsSchedule = showsSchedule
        self.showsCarePeriods = showsCarePeriods
        self.saveExperimentPeriod = saveExperimentPeriod
        _experimentStart = State(initialValue: experimentStart)
        _experimentDuration = State(initialValue: experimentDuration)
        _durationChoice = State(initialValue: [7, 14, 21, 30].contains(experimentDuration) ? experimentDuration : 0)
        self.save = save
        _routineTitle = State(initialValue: initialTitle)
        _iconName = State(initialValue: initialIcon)
        _scheduledWeekdaysMask = State(initialValue: initialScheduledWeekdaysMask)
        _isGrouped = State(initialValue: initialIsGrouped)
        _stepDrafts = State(initialValue: initialSteps)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.title2.weight(.semibold))
            if allowsTitleEditing {
                TextField("Routine name", text: $routineTitle)
                    .textFieldStyle(.roundedBorder)
            } else {
                Text(routineTitle).font(.headline)
            }

            if saveExperimentPeriod != nil {
                VStack(alignment: .leading, spacing: 10) {
                    DatePicker("Start date", selection: $experimentStart, displayedComponents: .date)
                    Picker("Duration", selection: $durationChoice) {
                        ForEach([7, 14, 21, 30], id: \.self) { days in
                            Text("\(days) days").tag(days)
                        }
                        Text("Custom").tag(0)
                    }
                    .onChange(of: durationChoice) { _, days in
                        if days > 0 { experimentDuration = days }
                    }
                    if durationChoice == 0 {
                        TextField("Days", value: $experimentDuration, format: .number)
                            .textFieldStyle(.roundedBorder)
                    }
                    if let end = Calendar.autoupdatingCurrent.date(byAdding: .day, value: max(1, experimentDuration) - 1, to: experimentStart) {
                        Text("Ends \(end.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            if allowsTypeSelection {
                Toggle("Grouped routine", isOn: $isGrouped)
                    .onChange(of: isGrouped) { _, grouped in
                        if grouped && stepDrafts.isEmpty { stepDrafts = [RoutineStepDraft()] }
                    }
                Text("Grouped routines open a nightly checklist instead of completing immediately.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                Label(isGrouped ? "Grouped routine" : "Simple routine", systemImage: isGrouped ? "checklist" : "checkmark.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            if !showsCarePeriods {
                Text("Icon")
                    .font(.headline)
                HStack {
                    ForEach(icons, id: \.self) { icon in
                        Button {
                            iconName = icon
                        } label: {
                            Image(systemName: icon)
                                .frame(width: 28, height: 28)
                                .background(iconName == icon ? JournalPalette.ember.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 7))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(icon)
                        .accessibilityValue(iconName == icon ? "Selected" : "Not selected")
                        .accessibilityAddTraits(iconName == icon ? .isSelected : [])
                    }
                }
            }

            if showsSchedule {
              VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Days")
                        .font(.headline)
                    Spacer()
                    Button(scheduledWeekdaysMask == RoutineSchedule.allDaysMask ? "Every day" : "Select all") {
                        scheduledWeekdaysMask = RoutineSchedule.allDaysMask
                    }
                    .buttonStyle(.link)
                    .disabled(scheduledWeekdaysMask == RoutineSchedule.allDaysMask)
                }

                HStack(spacing: 6) {
                    ForEach(RoutineWeekday.allCases) { weekday in
                        weekdayButton(weekday)
                    }
                }
                Text(scheduleSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
              }
            }

            if isGrouped {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Checklist Steps").font(.headline)
                        Spacer()
                        Button("Add Step", systemImage: "plus") {
                            stepDrafts.append(RoutineStepDraft(carePeriod: showsCarePeriods ? .morning : nil, dailySchedule: showsCarePeriods ? DailyStepScheduleDraft() : nil))
                        }
                    }
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(stepDrafts) { draft in stepRow(draft) }
                        }
                        .padding(.trailing, 20)
                        .padding(.vertical, 4)
                    }
                    .frame(maxHeight: showsCarePeriods ? 360 : 190)
                    if stepDrafts.isEmpty {
                        Text("Add at least one step.").font(.caption).foregroundStyle(.red)
                    }
                }
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { performSave() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(24)
        .frame(width: 470)
        .foregroundStyle(Color.primary)
        .background(.background)
        .sheet(item: $editingScheduleFor) { draft in
            RoutineScheduleDetailsEditor(title: draft.title, initialSchedule: draft.dailySchedule ?? DailyStepScheduleDraft()) { schedule in
                updateSchedule(for: draft.id) { $0 = schedule }
            }
        }
    }

    private func performSave() {
        do {
            try save(routineTitle, iconName, scheduledWeekdaysMask, isGrouped, isGrouped ? stepDrafts : [])
            try saveExperimentPeriod?(experimentStart, experimentDuration)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private var canSave: Bool {
        (saveExperimentPeriod == nil || (1...3650).contains(experimentDuration)) &&
        !routineTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        scheduledWeekdaysMask != 0 &&
        (!isGrouped || (!stepDrafts.isEmpty && stepDrafts.allSatisfy {
            !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            ($0.dailySchedule.map { $0.weekdaysMask != 0 } ?? true)
        }))
    }

    private func stepRow(_ draft: RoutineStepDraft) -> some View {
        VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .help("Drag to reorder")
                .draggable(draft.id.uuidString)
            if isFixedExercise(draft) {
                Text("Exercise").frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("Step title", text: binding(for: draft.id).title).textFieldStyle(.roundedBorder)
            }
            if showsCarePeriods {
                Picker("Time of day", selection: binding(for: draft.id).carePeriod) {
                    ForEach(DailyCarePeriod.allCases) { period in
                        Text(period.title).tag(Optional(period))
                    }
                }
                .labelsHidden()
                .frame(width: 115)
                .accessibilityLabel("Time of day for \(draft.title)")
            }
            if !isFixedExercise(draft) {
                Button { stepDrafts.removeAll { $0.id == draft.id } } label: {
                    Label("Delete Step", systemImage: "trash").frame(width: 28, height: 28)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                .help("Delete \(draft.title)")
            }
        }
        if showsCarePeriods && !isFixedExercise(draft) {
            Button("Schedule & details") { editingScheduleFor = draft }
                .buttonStyle(.borderless)
                .font(.caption)
        }
        }
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { identifiers, _ in
            guard let value = identifiers.first, let sourceID = UUID(uuidString: value) else { return false }
            return move(sourceID, before: draft.id)
        }
    }

    private func isFixedExercise(_ draft: RoutineStepDraft) -> Bool {
        showsCarePeriods && draft.title == "Exercise" && draft.dailySchedule?.linkedCategory == .exercise
    }

    private func updateSchedule(for id: UUID, change: (inout DailyStepScheduleDraft) -> Void) {
        let draftBinding = binding(for: id)
        var draft = draftBinding.wrappedValue
        var schedule = draft.dailySchedule ?? DailyStepScheduleDraft()
        change(&schedule)
        draft.dailySchedule = schedule
        draftBinding.wrappedValue = draft
    }

    private func binding(for id: UUID) -> Binding<RoutineStepDraft> {
        Binding(
            get: { stepDrafts.first(where: { $0.id == id }) ?? RoutineStepDraft(id: id) },
            set: { updated in
                guard let index = stepDrafts.firstIndex(where: { $0.id == id }) else { return }
                stepDrafts[index] = updated
            }
        )
    }

    private func move(_ sourceID: UUID, before targetID: UUID) -> Bool {
        guard sourceID != targetID,
              let source = stepDrafts.firstIndex(where: { $0.id == sourceID }),
              let target = stepDrafts.firstIndex(where: { $0.id == targetID }) else { return false }
        let moved = stepDrafts.remove(at: source)
        stepDrafts.insert(moved, at: min(target, stepDrafts.endIndex))
        return true
    }

    private func weekdayButton(_ weekday: RoutineWeekday) -> some View {
        let selected = RoutineSchedule.contains(weekday, in: scheduledWeekdaysMask)
        return Button {
            scheduledWeekdaysMask = RoutineSchedule.toggling(weekday, in: scheduledWeekdaysMask)
        } label: {
            Text(weekday.shortName)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 28)
                .background(selected ? JournalPalette.raised : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                .foregroundStyle(selected ? JournalPalette.ink : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(weekday.shortName)
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var scheduleSummary: String {
        let selected = RoutineWeekday.allCases.filter { RoutineSchedule.contains($0, in: scheduledWeekdaysMask) }
        if selected.isEmpty { return "Choose at least one day." }
        if selected.count == RoutineWeekday.allCases.count { return "Appears every day." }
        return "Appears on " + selected.map(\.shortName).joined(separator: ", ") + "."
    }
}

private struct RoutineScheduleDetailsEditor: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let save: (DailyStepScheduleDraft) -> Void
    @State private var schedule: DailyStepScheduleDraft
    @State private var pastedText = ""

    init(title: String, initialSchedule: DailyStepScheduleDraft, save: @escaping (DailyStepScheduleDraft) -> Void) {
        self.title = title
        self.save = save
        _schedule = State(initialValue: initialSchedule)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Schedule & details").font(.title2.weight(.semibold))
            Text(title).foregroundStyle(.secondary)
            Text("Habit days").font(.headline)
            RoutineDaysPicker(mask: $schedule.weekdaysMask, title: title)
            if schedule.weekdaysMask == 0 {
                Text("Choose at least one day.").font(.caption).foregroundStyle(.red)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    DisclosureGroup("Weekday notes") {
                        VStack(spacing: 8) {
                            ForEach(RoutineWeekday.allCases) { day in
                                if RoutineSchedule.contains(day, in: schedule.weekdaysMask) {
                                    HStack {
                                        Text(day.shortName).frame(width: 36, alignment: .leading)
                                        TextField("Note (optional)", text: $schedule.variations[day.rawValue])
                                            .textFieldStyle(.roundedBorder)
                                            .accessibilityLabel("\(day.fullName) note for \(title)")
                                    }
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                    Divider()
                    if schedule.linkedCategory == nil {
                        Text("Routine details").font(.headline)
                        if schedule.details.isEmpty {
                            Text("Add the products or steps you want to remember.")
                                .font(.callout).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, minHeight: 100)
                        }
                        ForEach($schedule.details) { $item in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 10) {
                                    Image(systemName: "line.3.horizontal")
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24, height: 28)
                                        .contentShape(Rectangle())
                                        .draggable(item.id.uuidString)
                                        .help("Drag to reorder")
                                        .accessibilityLabel("Reorder \(item.title)")
                                        .accessibilityAdjustableAction { direction in
                                            guard let index = schedule.details.firstIndex(where: { $0.id == item.id }) else { return }
                                            let destination = direction == .increment ? index + 1 : index - 1
                                            guard schedule.details.indices.contains(destination) else { return }
                                            schedule.details.swapAt(index, destination)
                                        }
                                    TextField("Detail", text: $item.title)
                                        .textFieldStyle(.plain)
                                    RoutineDaysPicker(mask: $item.weekdaysMask, title: item.title,
                                                      enabledMask: schedule.weekdaysMask)
                                    Menu {
                                        Button("Remove", systemImage: "trash", role: .destructive) {
                                            schedule.details.removeAll { $0.id == item.id }
                                        }
                                    } label: {
                                        Image(systemName: "ellipsis")
                                            .frame(width: 24, height: 28)
                                    }
                                    .menuStyle(.borderlessButton)
                                    .fixedSize()
                                    .accessibilityLabel("Options for \(item.title)")
                                }
                                if item.weekdaysMask == 0 {
                                    Text("Choose at least one day.").font(.caption).foregroundStyle(.red)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                            .dropDestination(for: String.self) { identifiers, _ in
                                guard let value = identifiers.first, let sourceID = UUID(uuidString: value) else { return false }
                                return move(sourceID, before: item.id)
                            }
                        }
                    }
                }
                .padding(.trailing, 12)
            }
            .frame(height: 320)
            if schedule.linkedCategory == nil {
                HStack(alignment: .top, spacing: 10) {
                    TextField("Add a detail…", text: $pastedText, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addDetails)
                    Button(action: addDetails) {
                        Label("Add detail", systemImage: "plus")
                    }
                    .disabled(RoutineDetailDraft.parse(pastedText).isEmpty)
                }
                Text("You can also paste several details, one per line.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Done") {
                    var updated = schedule
                    updated.details += RoutineDetailDraft.parse(pastedText)
                    save(updated)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(schedule.weekdaysMask == 0 || schedule.details.contains { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.weekdaysMask == 0 })
            }
        }
        .padding(24)
        .frame(width: 560)
        .foregroundStyle(Color.primary)
        .background(.background)
    }

    private func addDetails() {
        schedule.details.append(contentsOf: RoutineDetailDraft.parse(pastedText))
        pastedText = ""
    }

    private func move(_ sourceID: UUID, before targetID: UUID) -> Bool {
        guard sourceID != targetID,
              let source = schedule.details.firstIndex(where: { $0.id == sourceID }),
              let target = schedule.details.firstIndex(where: { $0.id == targetID }) else { return false }
        let moved = schedule.details.remove(at: source)
        schedule.details.insert(moved, at: min(target, schedule.details.endIndex))
        return true
    }
}

private struct RoutineDaysPicker: View {
    @Binding var mask: Int
    let title: String
    var enabledMask: Int = RoutineSchedule.allDaysMask

    var body: some View {
        HStack(spacing: 3) {
            ForEach(RoutineWeekday.allCases) { day in
                let enabled = RoutineSchedule.contains(day, in: enabledMask)
                let selected = enabled && RoutineSchedule.contains(day, in: mask)
                Button {
                    mask = RoutineSchedule.toggling(day, in: mask)
                } label: {
                    Text(String(day.shortName.prefix(1)))
                        .font(.caption.weight(.medium))
                        .frame(width: 22, height: 28)
                        .background(selected ? JournalPalette.raised : Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                        .foregroundStyle(selected ? JournalPalette.ink : Color.primary)
                }
                .buttonStyle(.plain)
                .disabled(!enabled)
                .help(day.fullName)
                .accessibilityLabel("\(day.fullName) for \(title)")
                .accessibilityValue(selected ? "Selected" : "Not selected")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Button("All") { mask = RoutineSchedule.allDaysMask }
                .font(.caption)
                .buttonStyle(.borderless)
                .help("Select every routine day")
        }
        .fixedSize()
    }
}
