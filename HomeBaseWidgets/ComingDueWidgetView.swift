import SwiftUI
import WidgetKit

struct ComingDueWidgetView: View {
    let entry: RightNowEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("COMING DUE").font(.caption2.weight(.semibold)).tracking(1)
            if entry.state != nil, let items = entry.snapshot?.careItems {
                let due = items.filter { $0.daysUntilDue(at: entry.date) <= 5 }
                    .sorted { $0.dueDate == $1.dueDate ? $0.title < $1.title : $0.dueDate < $1.dueDate }
                if due.isEmpty { Label("All caught up", systemImage: "checkmark.circle").font(.headline) }
                ForEach(Array(due.prefix(family == .systemSmall ? 2 : 3))) { item in row(item) }
            } else { Text("Open HomeBase to refresh").font(.caption) }
            Spacer(minLength: 0)
        }
        .fontDesign(.rounded).foregroundStyle(JournalPalette.paperInk)
    }

    private func row(_ item: WidgetCareItem) -> some View {
        let days = item.daysUntilDue(at: entry.date)
        let highlighted = days >= 0 || item.kind == "doctorVisits"
        return HStack(spacing: family == .systemSmall ? 6 : 9) {
            Image(systemName: item.iconName).frame(width: family == .systemSmall ? 14 : 20).accessibilityHidden(true)
            Link(destination: HomeBaseWidgetLink.page(item.kind, date: entry.date)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.caption.weight(highlighted ? .bold : .regular)).lineLimit(family == .systemSmall ? 2 : 1)
                        .foregroundStyle(highlighted ? JournalPalette.plannerAccent : JournalPalette.paperInk)
                    if family == .systemSmall { dueLabel(days) }
                }
            }
            Spacer(minLength: 0)
            if family != .systemSmall { dueLabel(days) }
            if item.kind != "doctorVisits" {
                Button(intent: WidgetCompletionIntent(url: HomeBaseWidgetLink.page(item.kind, id: item.id, complete: true, date: entry.date))) {
                    Image(systemName: "circle")
                        .overlay {
                            if days < 0 { Circle().fill(JournalPalette.plannerAccent).frame(width: 5, height: 5) }
                        }
                }.buttonStyle(.plain).accessibilityLabel("Complete \(item.title)")
            }
        }.frame(minHeight: family == .systemSmall ? 43 : 27)
    }

    private func dueLabel(_ days: Int) -> some View {
        Text(days < 0 ? "\(-days)d late" : days == 0 ? "Today" : "\(days)d").font(.caption2)
    }
}
