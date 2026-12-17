import SwiftData
import SwiftUI

struct ExperimentDayEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let routine: Routine
    let date: Date
    @State private var selectedSteps: Set<UUID>
    @State private var errorMessage: String?

    init(routine: Routine, date: Date) {
        self.routine = routine
        self.date = date
        _selectedSteps = State(initialValue: Set(routine.steps.filter {
            RoutineGroupCompletionStore.isComplete($0, on: date)
        }.map(\.id)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(routine.title).font(.title2.weight(.semibold))
            Text(date.formatted(date: .complete, time: .omitted))
                .foregroundStyle(.secondary)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(routine.steps.sorted { $0.order < $1.order }) { step in
                        Button {
                            if selectedSteps.contains(step.id) { selectedSteps.remove(step.id) }
                            else { selectedSteps.insert(step.id) }
                        } label: {
                            Label(step.title, systemImage: selectedSteps.contains(step.id) ? "checkmark.circle.fill" : "circle")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(selectedSteps.contains(step.id) ? "Selected" : "Not selected")
                    }
                }
            }.frame(maxHeight: 280)
            Button("Select all") { selectedSteps = Set(routine.steps.map(\.id)) }
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 380)
    }

    private func save() {
        guard Calendar.autoupdatingCurrent.startOfDay(for: date) <= Calendar.autoupdatingCurrent.startOfDay(for: .now) else { return }
        do {
            for step in routine.steps {
                let completed = RoutineGroupCompletionStore.isComplete(step, on: date)
                if selectedSteps.contains(step.id) && !completed {
                    _ = try RoutineGroupCompletionStore.complete(step, in: routine, at: date, in: modelContext)
                } else if !selectedSteps.contains(step.id) && completed {
                    try RoutineGroupCompletionStore.uncomplete(step, in: routine, at: date, in: modelContext)
                }
            }
            let periods = try modelContext.fetch(FetchDescriptor<ExperimentPeriod>())
            if let archiveID = periods.first(where: { $0.routineID == routine.id })?.archiveRecordID,
               let archive = try modelContext.fetch(FetchDescriptor<ExperimentArchiveRecord>()).first(where: { $0.id == archiveID }) {
                archive.totalActiveDays = Set(routine.steps.flatMap(\.completions).map { CivilDay(date: $0.date).key }).count
                try modelContext.save()
            }
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}
