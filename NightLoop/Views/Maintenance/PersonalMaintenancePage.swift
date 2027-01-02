import SwiftData
import SwiftUI

private func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .rounded)
}

private func shortDate(_ date: Date) -> String {
    date.formatted(.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US")))
}

struct PersonalMaintenancePage: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \MaintenanceItem.title) private var allItems: [MaintenanceItem]
    @Query private var savedAreas: [MaintenanceItemArea]
    let date: Date
    @ObservedObject var undoCoordinator: CompletionUndoCoordinator
    let close: () -> Void
    @AppStorage("personalMaintenanceGrouping") private var grouping = "area"
    @State private var openGroups: Set<String> = []
    @State private var showsNewItem = false
    @State private var showsSetDates = false
    @State private var selectedItem: MaintenanceItem?
    @State private var errorMessage: String?

    private let kind = MaintenanceKind.personalMaintenance
    private var items: [MaintenanceItem] { allItems.filter { $0.kind == kind.rawValue } }
    private var scheduled: [MaintenanceItem] { items.filter { $0.frequency != MaintenanceFrequency.weekly.rawValue } }
    private var datedCount: Int { items.filter { !$0.records.isEmpty }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                if items.isEmpty {
                    ContentUnavailableView("No \(kind.pluralName) Yet", systemImage: kind.iconName,
                        description: Text("Add your first \(kind.itemName.lowercased()) to track its schedule and history."))
                        .foregroundStyle(JournalPalette.paperInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 24)
                        .journalCard()
                } else {
                    upNext
                    legacyWeekly
                    groupList
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showsNewItem) { MaintenanceEditorView(kind: kind) }
        .sheet(isPresented: $showsSetDates) { SetDatesView() }
        .sheet(item: $selectedItem) { item in
            MaintenanceDetailView(item: item, kind: kind, undoCoordinator: undoCoordinator)
        }
        .alert("Could Not Record Completion", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(errorMessage ?? "Please try again.") }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(action: close) {
                    Label("Home", systemImage: "chevron.left")
                        .font(text(13))
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(JournalPalette.timePickerCream.opacity(0.8))
                Spacer()
                Button { showsNewItem = true } label: {
                    Label("Add task", systemImage: "plus")
                        .font(text(13, .semibold))
                        .foregroundStyle(JournalPalette.plannerAccent)
                        .padding(.horizontal, 16)
                        .frame(height: 28)
                        .background(JournalPalette.timePickerCream, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Text(kind.title)
                .font(text(22, .bold))
                .foregroundStyle(JournalPalette.timePickerCream)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Text("\(items.count) task\(items.count == 1 ? "" : "s") · \(datedCount) with a date")
                    .font(text(13))
                    .foregroundStyle(JournalPalette.secondaryInk)
                Spacer()
                HStack(spacing: 0) {
                    segment("By area", "area")
                    segment("By frequency", "frequency")
                }
                .background(.black.opacity(0.18), in: Capsule())
            }
        }
    }

    private func segment(_ title: String, _ value: String) -> some View {
        Button { grouping = value } label: {
            Text(title)
                .font(text(11, .bold))
                .foregroundStyle(grouping == value ? JournalPalette.plannerAccent : JournalPalette.secondaryInk)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(grouping == value ? JournalPalette.timePickerCream : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(grouping == value ? .isSelected : [])
    }

    // MARK: Up next

    private var upNext: some View {
        let soon = scheduled.filter { ($0.daysUntilDue(on: date) ?? 8) <= 7 }.sorted(by: MaintenanceItem.dueOrder)
        let undated = items.count - datedCount
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("UP NEXT").font(text(11, .bold)).tracking(0.66).foregroundStyle(JournalPalette.plannerAccent)
                    Text("Next 7 days").font(text(17, .bold))
                }
                Spacer()
                ring
            }
            if soon.isEmpty {
                Text("Nothing due in the next 7 days").font(text(13)).foregroundStyle(JournalPalette.paperSecondaryInk)
            } else {
                VStack(spacing: 8) { ForEach(soon.prefix(3)) { upNextRow($0) } }
            }
            if undated > 0 {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(undated) task\(undated == 1 ? " has" : "s have") no date yet").font(text(13, .bold))
                        Text("Add one and Homebase reminds you.").font(text(11))
                    }
                    Spacer(minLength: 0)
                    Button { showsSetDates = true } label: { VinoCapsule(title: "Set dates") }
                        .buttonStyle(.plain)
                }
                .padding(12)
                .background(JournalPalette.plannerAccent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(JournalPalette.paperRule.opacity(0.45), lineWidth: 4)
            Circle().trim(from: 0, to: items.isEmpty ? 0 : Double(datedCount) / Double(items.count))
                .stroke(JournalPalette.plannerAccent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(datedCount)/\(items.count)").font(text(11, .bold))
        }
        .frame(width: 40, height: 40)
        .accessibilityElement()
        .accessibilityLabel("\(datedCount) of \(items.count) tasks have a date")
    }

    private func upNextRow(_ item: MaintenanceItem) -> some View {
        let days = item.daysUntilDue(on: date) ?? 0
        let when = days < 0 ? "Overdue" : days == 0 ? "Due today"
            : "\(item.nextDueDate().map(shortDate) ?? "") · in \(days) day\(days == 1 ? "" : "s")"
        return HStack(spacing: 8) {
            completionCircle(item)
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    nameButton(item, weight: .semibold)
                    Text(when).font(text(11, .bold)).foregroundStyle(JournalPalette.plannerAccent).fixedSize()
                }
                ThinBar(value: item.cycleElapsed(on: date))
            }
        }
        .frame(minHeight: 40)
    }

    // MARK: Groups

    private struct TaskGroup: Identifiable {
        let id: String
        let title: String
        let icon: String
        let fraction: Double?
        let tasks: [MaintenanceItem]
    }

    private var groups: [TaskGroup] {
        let all: [TaskGroup] = grouping == "area"
            ? MaintenanceArea.allCases.map { area in
                TaskGroup(id: area.rawValue, title: area.title, icon: area.iconName, fraction: nil,
                          tasks: scheduled.filter { MaintenanceArea.of($0, saved: savedAreas) == area })
            }
            : kind.frequencies.map { frequency in
                let fraction: Double = switch frequency {
                case .monthly: 1.0 / 12
                case .quarterly: 0.25
                case .semiannual: 0.5
                default: 1
                }
                return TaskGroup(id: frequency.rawValue, title: frequency.title, icon: "", fraction: fraction,
                                 tasks: scheduled.filter { $0.frequency == frequency.rawValue })
            }
        return all.filter { !$0.tasks.isEmpty }
    }

    private var groupList: some View {
        let groups = groups
        return VStack(spacing: 0) {
            ForEach(groups) { group in
                let open = openGroups.contains(group.id)
                let next = group.tasks.compactMap { $0.nextDueDate() }.min()
                Button { openGroups.formSymmetricDifference([group.id]) } label: {
                    HStack(spacing: 12) {
                        groupSquare(group, open: open)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(group.title).font(text(13, .bold))
                            if let next {
                                Text("Next: \(shortDate(next))").font(text(11)).foregroundStyle(JournalPalette.plannerAccent)
                            } else {
                                Text("No dates yet").font(text(11)).foregroundStyle(JournalPalette.paperSecondaryInk)
                            }
                        }
                        Spacer()
                        Text("\(group.tasks.count)").font(text(13))
                        Image(systemName: open ? "chevron.down" : "chevron.right").font(text(11)).frame(width: 12)
                    }
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(open ? "Expanded" : "Collapsed")
                if open {
                    ForEach(group.tasks.sorted(by: MaintenanceItem.dueOrder)) { taskRow($0) }
                        .padding(.leading, 40)
                }
                if group.id != groups.last?.id {
                    Rectangle().fill(JournalPalette.paperRule.opacity(0.6)).frame(height: 1)
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 16)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
    }

    @ViewBuilder
    private func groupSquare(_ group: TaskGroup, open: Bool) -> some View {
        let solid = open && group.fraction != nil
        let color = solid ? JournalPalette.timePickerCream : JournalPalette.plannerAccent
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(JournalPalette.plannerAccent.opacity(solid ? 1 : 0.1))
            if let fraction = group.fraction {
                Circle().stroke(color, lineWidth: 1.5).frame(width: 16, height: 16)
                Pie(fraction: fraction).fill(color).frame(width: 16, height: 16)
            } else {
                Image(systemName: group.icon).font(text(13)).foregroundStyle(color)
            }
        }
        .frame(width: 28, height: 28)
        .accessibilityHidden(true)
    }

    private func taskRow(_ item: MaintenanceItem) -> some View {
        let urgent = (item.daysUntilDue(on: date) ?? 8) <= 7
        return HStack(spacing: 8) {
            completionCircle(item)
            nameButton(item)
            if let due = item.nextDueDate() {
                Text(shortDate(due)).font(text(11, urgent ? .bold : .regular))
                    .foregroundStyle(urgent ? JournalPalette.plannerAccent : JournalPalette.paperInk).fixedSize()
            } else {
                Text("No date").font(text(11)).foregroundStyle(JournalPalette.paperSecondaryInk).fixedSize()
            }
            if grouping == "area" {
                Text(chip(item.frequency)).font(text(11))
                    .frame(width: 40, height: 24)
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(JournalPalette.paperRule) }
            } else {
                let area = MaintenanceArea.of(item, saved: savedAreas)
                Image(systemName: area.iconName).font(text(11))
                    .foregroundStyle(JournalPalette.plannerAccent)
                    .frame(width: 24, height: 24)
                    .background(JournalPalette.plannerAccent.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
                    .accessibilityLabel(area.title)
            }
        }
        .padding(.vertical, 4)
    }

    private func chip(_ frequency: String) -> String {
        switch MaintenanceFrequency(rawValue: frequency) {
        case .monthly: "1 mo"
        case .quarterly: "3 mo"
        case .semiannual: "6 mo"
        case .yearly: "1 yr"
        default: "1 wk"
        }
    }

    /// Weekly tasks saved before personal maintenance became monthly or longer.
    @ViewBuilder
    private var legacyWeekly: some View {
        let legacy = items.filter { $0.frequency == MaintenanceFrequency.weekly.rawValue }
        if !legacy.isEmpty {
            JournalSection(title: "Choose a frequency", systemImage: "calendar") {
                Text("Edit these existing tasks to choose a monthly or longer frequency.")
                    .font(text(11)).foregroundStyle(JournalPalette.paperSecondaryInk)
                ForEach(legacy) { item in
                    HStack(spacing: 8) {
                        completionCircle(item)
                        nameButton(item)
                    }
                }
            }
        }
    }

    // MARK: Row pieces

    private func completionCircle(_ item: MaintenanceItem) -> some View {
        let completed = item.isRecorded(on: date)
        let overdue = item.daysUntilDue(on: date).map { $0 < 0 } ?? false
        return Toggle(isOn: Binding(get: { completed }, set: { if $0 { complete(item) } })) { EmptyView() }
            .toggleStyle(JournalCompletionStyle(title: item.title, overdue: overdue))
            .disabled(completed)
    }

    private func nameButton(_ item: MaintenanceItem, weight: Font.Weight = .regular) -> some View {
        Button { selectedItem = item } label: {
            Text(item.title)
                .font(text(13, weight))
                .strikethrough(item.isRecorded(on: date))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open details and history for \(item.title)")
    }

    private func complete(_ item: MaintenanceItem) {
        do {
            let recordID = try MaintenanceStore.record(item, on: date, in: modelContext).id
            undoCoordinator.offer(message: "Completed \(item.title)") {
                do { try MaintenanceStore.removeRecord(id: recordID, in: modelContext) }
                catch { errorMessage = error.localizedDescription }
            }
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct SetDatesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MaintenanceItem.title) private var allItems: [MaintenanceItem]
    @Query private var savedAreas: [MaintenanceItemArea]
    @State private var answers: [UUID: RoughLastDone] = [:]
    @State private var errorMessage: String?

    private var undated: [MaintenanceItem] {
        allItems.filter { $0.kind == MaintenanceKind.personalMaintenance.rawValue && $0.records.isEmpty }
    }
    private var dateCount: Int { answers.values.filter { $0.daysAgo != nil }.count }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("When did you last do these?").font(text(17, .bold))
                Text("A rough guess is fine. Homebase works out the next date for each one.")
                    .font(text(13)).foregroundStyle(JournalPalette.paperSecondaryInk)
                ThinBar(value: undated.isEmpty ? 0 : Double(answers.count) / Double(undated.count))
                Text("\(answers.count) of \(undated.count) set")
                    .font(text(11, .bold)).foregroundStyle(JournalPalette.plannerAccent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(MaintenanceArea.allCases) { area in
                        let tasks = undated.filter { MaintenanceArea.of($0, saved: savedAreas) == area }
                        if !tasks.isEmpty {
                            Text(area.title.uppercased())
                                .font(text(11, .bold)).foregroundStyle(JournalPalette.plannerAccent)
                            ForEach(tasks) { question($0) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            if let errorMessage {
                Text(errorMessage).font(text(11)).foregroundStyle(JournalPalette.plannerAccent)
            }
            HStack {
                Button("Skip for now") { dismiss() }
                    .buttonStyle(.plain).font(text(13))
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(action: save) { VinoCapsule(title: "Save \(dateCount) date\(dateCount == 1 ? "" : "s")") }
                    .buttonStyle(.plain)
                    .disabled(dateCount == 0)
                    .opacity(dateCount == 0 ? 0.45 : 1)
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
        }
        .frame(width: 372, height: 496)
        .foregroundStyle(JournalPalette.paperInk)
        .background(JournalPalette.timePickerCream)
    }

    private func question(_ item: MaintenanceItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(text(13))
                Spacer()
                Text(MaintenanceFrequency(rawValue: item.frequency)?.title ?? item.frequency)
                    .font(text(11)).foregroundStyle(JournalPalette.paperSecondaryInk)
            }
            HStack(spacing: 4) {
                ForEach(RoughLastDone.allCases) { choice in
                    let chosen = answers[item.id] == choice
                    Button { answers[item.id] = chosen ? nil : choice } label: {
                        Text(choice.rawValue).font(text(11))
                            .foregroundStyle(chosen ? JournalPalette.timePickerCream : JournalPalette.paperInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 24)
                            .background(chosen ? JournalPalette.plannerAccent : .clear, in: RoundedRectangle(cornerRadius: 12))
                            .overlay { RoundedRectangle(cornerRadius: 12).stroke(chosen ? .clear : JournalPalette.paperRule) }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.title): \(choice.rawValue)")
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
    }

    private func save() {
        do {
            try MaintenanceStore.recordRough(
                undated.compactMap { item in answers[item.id].map { (item, $0) } }, in: modelContext)
            dismiss()
        } catch { errorMessage = error.localizedDescription }
    }
}

private struct VinoCapsule: View {
    let title: String

    var body: some View {
        Text(title)
            .font(text(13, .semibold))
            .foregroundStyle(JournalPalette.timePickerCream)
            .padding(.horizontal, 16)
            .frame(height: 28)
            .background(JournalPalette.plannerAccent, in: Capsule())
    }
}

private struct ThinBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(JournalPalette.paperRule.opacity(0.45))
                Capsule().fill(JournalPalette.plannerAccent).frame(width: geometry.size.width * value)
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }
}

private struct Pie: Shape {
    let fraction: Double

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        if fraction >= 1 { return Path(ellipseIn: rect) }
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(-90),
                    endAngle: .degrees(-90 + 360 * fraction), clockwise: false)
        path.closeSubpath()
        return path
    }
}
