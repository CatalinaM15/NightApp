import SwiftData
import SwiftUI

struct MaintenancePage: View {
    @Query(sort: \MaintenanceItem.title) private var items: [MaintenanceItem]
    @Query private var choreOrders: [WeeklyChoreOrder]
    let kind: MaintenanceKind
    let date: Date
    @ObservedObject var undoCoordinator: CompletionUndoCoordinator
    let close: () -> Void
    @State private var showsNewItem = false
    @State private var newFrequency: MaintenanceFrequency = .monthly
    @State private var selectedItem: MaintenanceItem?
    @State private var selectedDay: RoutineWeekday?

    private var displayedFrequencies: [MaintenanceFrequency] {
        kind.frequencies.filter { frequency in
            frequency == .weekly || matchingItems.contains { $0.frequency == frequency.rawValue }
        }
    }

    private var matchingItems: [MaintenanceItem] { items.filter { $0.kind == kind.rawValue } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button(action: close) {
                        Label("Home", systemImage: "chevron.left")
                            .frame(minHeight: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(JournalPalette.timePickerCream.opacity(0.8))
                    Spacer()
                    Button("Add \(kind.itemName)", systemImage: "plus") {
                        newFrequency = .monthly
                        showsNewItem = true
                    }
                    .buttonStyle(JournalActionButtonStyle())
                }
                VStack(alignment: .leading, spacing: 8) {
                    Label(kind.title, systemImage: kind.iconName)
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .foregroundStyle(JournalPalette.timePickerCream)
                }
                .padding(.vertical, 8)
                if kind == .personalMaintenance {
                    let legacy = matchingItems.filter { $0.frequency == MaintenanceFrequency.weekly.rawValue }
                    if !legacy.isEmpty {
                        JournalSection(title: "Choose a frequency", systemImage: "calendar") {
                            Text("Edit these existing tasks to choose a monthly or longer frequency.")
                                .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                            ForEach(legacy) { item in
                                MaintenanceItemRow(item: item, kind: kind, date: date, undoCoordinator: undoCoordinator) {
                                    selectedItem = item
                                }
                            }
                        }
                    }
                }
                if matchingItems.isEmpty {
                    ContentUnavailableView("No \(kind.pluralName) Yet", systemImage: kind.iconName,
                        description: Text("Add your first \(kind.itemName.lowercased()) to track its schedule and history."))
                        .foregroundStyle(JournalPalette.paperInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                        .journalCard()
                } else {
                    ForEach(displayedFrequencies) { frequency in
                        JournalSection(title: frequency.title, systemImage: frequency == .weekly ? "calendar" : "clock") {
                            if frequency == .weekly {
                                weeklySchedule
                            } else {
                                let entries = matchingItems.filter { $0.frequency == frequency.rawValue }
                                ForEach(entries) { item in
                                    MaintenanceItemRow(item: item, kind: kind, date: date, undoCoordinator: undoCoordinator) {
                                        selectedItem = item
                                    }
                                }
                            }
                        } accessory: {
                            Button("Add \(kind.itemName)", systemImage: "plus") {
                                newFrequency = frequency
                                showsNewItem = true
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(JournalIconButtonStyle())
                            .help("Add \(frequency.title.lowercased()) \(kind.itemName.lowercased())")
                        }
                    }
                }
            }
            .padding(20)
        }
        .sheet(isPresented: $showsNewItem) {
            MaintenanceEditorView(kind: kind, initialFrequency: newFrequency)
        }
        .sheet(item: $selectedItem) { item in
            MaintenanceDetailView(item: item, kind: kind, undoCoordinator: undoCoordinator)
        }
        .sheet(item: $selectedDay) { day in
            WeeklyChoreDayView(kind: kind, weekday: day, date: date, undoCoordinator: undoCoordinator)
        }
    }

    private var weeklySchedule: some View {
        VStack(spacing: 8) {
            ForEach(RoutineWeekday.allCases) { day in
                let entries = MaintenanceStore.weeklyChores(for: day.rawValue, kind: kind, among: matchingItems, orders: choreOrders)
                Button { selectedDay = day } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(day.fullName).font(.callout.weight(.medium)).frame(width: 84, alignment: .leading)
                        Text(entries.isEmpty ? "No tasks" : entries.map(\.title).joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(entries.isEmpty ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.right").font(.caption2)
                    }
                    .padding(.horizontal, 6)
                    .frame(minHeight: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("View tasks for \(day.fullName)")
            }
        }
    }
}

private struct WeeklyChoreDayView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [MaintenanceItem]
    @Query private var choreOrders: [WeeklyChoreOrder]
    let kind: MaintenanceKind
    let weekday: RoutineWeekday
    let date: Date
    @ObservedObject var undoCoordinator: CompletionUndoCoordinator
    @State private var errorMessage: String?
    @State private var showsNewItem = false
    @State private var selectedItem: MaintenanceItem?

    private var chores: [MaintenanceItem] {
        MaintenanceStore.weeklyChores(for: weekday.rawValue, kind: kind, among: items, orders: choreOrders)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(weekday.fullName).font(.title2.weight(.semibold))
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if chores.isEmpty { Text("No tasks for this day yet.").foregroundStyle(.secondary) }
                    ForEach(chores) { item in
                        HStack(spacing: 10) {
                            Image(systemName: "line.3.horizontal")
                                .foregroundStyle(.secondary)
                                .frame(width: 24, height: 32)
                                .contentShape(Rectangle())
                                .draggable(item.id.uuidString)
                                .help("Drag to reorder")
                                .accessibilityLabel("Reorder \(item.title)")
                                .accessibilityAdjustableAction { direction in
                                    guard let index = chores.firstIndex(where: { $0.id == item.id }) else { return }
                                    let target = direction == .increment ? index + 1 : index - 1
                                    guard chores.indices.contains(target) else { return }
                                    do { _ = try MaintenanceStore.moveWeeklyChore(item.id, to: chores[target].id, in: modelContext) }
                                    catch { errorMessage = error.localizedDescription }
                                }
                            MaintenanceItemRow(item: item, kind: kind, date: date, undoCoordinator: undoCoordinator) {
                                selectedItem = item
                            }
                        }
                        .contentShape(Rectangle())
                        .dropDestination(for: String.self) { values, _ in
                            guard let value = values.first, let id = UUID(uuidString: value) else { return false }
                            do { return try MaintenanceStore.moveWeeklyChore(id, to: item.id, in: modelContext) }
                            catch { errorMessage = error.localizedDescription; return false }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 360)
            if let errorMessage { Text(errorMessage).font(.caption).foregroundStyle(.red) }
            Button("Add \(kind.itemName)", systemImage: "plus") { showsNewItem = true }
            if let message = undoCoordinator.message {
                UndoToast(message: message, undo: undoCoordinator.undo)
            }
        }
        .padding(24)
        .frame(width: 420)
        .foregroundStyle(JournalPalette.paperInk)
        .background(JournalPalette.timePickerCream)
        .tint(JournalPalette.plannerAccent)
        .sheet(isPresented: $showsNewItem) {
            MaintenanceEditorView(kind: kind, initialFrequency: .weekly, initialWeekday: weekday.rawValue)
        }
        .sheet(item: $selectedItem) { item in
            MaintenanceDetailView(item: item, kind: kind, undoCoordinator: undoCoordinator)
        }
    }
}

private struct MaintenanceItemRow: View {
    @Query private var appointments: [DoctorAppointment]
    @Environment(\.modelContext) private var modelContext
    let item: MaintenanceItem
    let kind: MaintenanceKind
    let date: Date
    @ObservedObject var undoCoordinator: CompletionUndoCoordinator
    let open: () -> Void
    @State private var errorMessage: String?

    private var isWeekly: Bool { item.frequency == MaintenanceFrequency.weekly.rawValue }
    private var completed: Bool {
        isWeekly ? item.isRecordedThisWeek(on: date) : item.isRecorded(on: date)
    }

    var body: some View {
        let daysUntilDue = item.comingUpDays(on: date, appointments: appointments)
        let overdue = daysUntilDue.map { $0 < 0 } ?? false
        let dueSoon = daysUntilDue.map { (0...5).contains($0) } ?? false
        let highlighted = dueSoon || overdue
        HStack(alignment: .center, spacing: 10) {
            if kind != .doctorVisits {
                Toggle(isOn: Binding(get: { completed }, set: { if $0 { recordCompletion() } })) { EmptyView() }
                    .toggleStyle(JournalCompletionStyle(title: item.title, overdue: overdue))
                    .disabled(completed)
            }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title)
                        .font(.callout.weight(highlighted ? .semibold : .regular))
                        .strikethrough(completed && kind != .doctorVisits)
                        .foregroundStyle(highlighted ? JournalPalette.plannerAccent : completed && kind != .doctorVisits ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
                        .multilineTextAlignment(.leading)
                    if kind == .doctorVisits, let appointment = appointments.first(where: { $0.itemID == item.id }) {
                        Text("\(appointment.status(on: .now)) · \(appointment.start.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                    }
                    if !isWeekly && kind != .doctorVisits && !completed {
                        if overdue {
                            Label("Overdue", systemImage: "clock.badge.exclamationmark")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(JournalPalette.plannerAccent)
                        } else if let daysUntilDue, dueSoon {
                            Text(daysUntilDue == 0 ? "Due today" : daysUntilDue == 1 ? "Due tomorrow" : "Due in \(daysUntilDue) days")
                                .font(.caption)
                                .foregroundStyle(JournalPalette.plannerAccent)
                        }
                    }
                    if !isWeekly {
                        Text(kind != .doctorVisits ? item.elapsedText(on: date) : "Last visit: \(item.elapsedText(on: date))")
                            .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open details and history for \(item.title)")
            .accessibilityValue(overdue ? "Overdue" : dueSoon ? "Due within five days" : "")
            Image(systemName: "chevron.right")
                .font(.caption2).foregroundStyle(JournalPalette.paperSecondaryInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 7)
        .alert("Could Not Record Completion", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    private func recordCompletion() {
        do {
            let record = try MaintenanceStore.record(item, on: date, in: modelContext)
            let recordID = record.id
            undoCoordinator.offer(message: "Completed \(item.title)") {
                do { try MaintenanceStore.removeRecord(id: recordID, in: modelContext) }
                catch { errorMessage = error.localizedDescription }
            }
        } catch { errorMessage = error.localizedDescription }
    }
}
