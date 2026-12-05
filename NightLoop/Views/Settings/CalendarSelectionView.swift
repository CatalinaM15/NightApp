import AppKit
import EventKit
import SwiftUI

struct CalendarSelectionView: View {
    let calendars: [EKCalendar]
    @Binding var selection: CalendarSelection

    private var sources: [String] { Array(Set(calendars.map { $0.source.sourceIdentifier })).sorted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Calendars").font(.headline)
            Toggle("All calendars", isOn: Binding(
                get: { selection.includesAll },
                set: { selection = CalendarSelection(includesAll: $0) }
            ))
            Text("All includes calendars added later.").font(.caption).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sources, id: \.self) { source in
                        let items = calendars.filter { $0.source.sourceIdentifier == source }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(items.first?.source.title ?? "Account").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(items, id: \.calendarIdentifier) { calendar in
                                Toggle(isOn: Binding(
                                    get: { selection.contains(calendar.calendarIdentifier) },
                                    set: { _ in selection.toggle(calendar.calendarIdentifier, available: calendars.map(\.calendarIdentifier)) }
                                )) {
                                    HStack {
                                        Circle().fill(Color(nsColor: NSColor(cgColor: calendar.cgColor) ?? .gray)).frame(width: 8, height: 8)
                                        Text(calendar.title)
                                    }
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    if calendars.isEmpty { Text("No calendars available.").foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
        }
        .padding(16)
        .frame(width: 290)
        .foregroundStyle(Color.primary)
        .background(.background)
    }
}

