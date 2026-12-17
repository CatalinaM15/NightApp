import AppKit
import EventKit
import SwiftUI

struct CalendarSelectionView: View {
    let calendars: [EKCalendar]
    @Binding var selection: CalendarSelection
    var showsEditingControls = false
    @AppStorage(CalendarEditingPolicy.storageKey) private var storedPolicy = ""

    private var policy: CalendarEditingPolicy { CalendarEditingPolicy(storedValue: storedPolicy) }

    private var sources: [String] { Array(Set(calendars.map { $0.source.sourceIdentifier })).sorted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Calendars").font(.headline)
            Toggle("All calendars", isOn: Binding(
                get: { selection.includesAll },
                set: { selection = CalendarSelection(includesAll: $0) }
            ))
            Text("All includes calendars added later.").font(.caption).foregroundStyle(.secondary)
            if showsEditingControls {
                Toggle("Lock all calendar editing", isOn: Binding(
                    get: { policy.isLocked },
                    set: { value in var updated = policy; updated.isLocked = value; storedPolicy = updated.storedValue }
                ))
                Text("Unlock all editing, then unlock individual calendars to move or resize their events.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sources, id: \.self) { source in
                        let items = calendars.filter { $0.source.sourceIdentifier == source }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(items.first?.source.title ?? "Account").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            ForEach(items, id: \.calendarIdentifier) { calendar in
                                HStack {
                                    Toggle(isOn: Binding(
                                        get: { selection.contains(calendar.calendarIdentifier) },
                                        set: { _ in selection.toggle(calendar.calendarIdentifier, available: calendars.map(\.calendarIdentifier)) }
                                    )) {
                                        HStack {
                                            Circle().fill(JournalPalette.calendarAccent(for: calendar.calendarIdentifier)).frame(width: 8, height: 8)
                                            Text(calendar.title)
                                        }
                                    }
                                    .toggleStyle(.checkbox)
                                    Spacer(minLength: 4)
                                    if showsEditingControls {
                                        Button {
                                            var updated = policy
                                            if !updated.unlockedCalendars.insert(calendar.calendarIdentifier).inserted {
                                                updated.unlockedCalendars.remove(calendar.calendarIdentifier)
                                            }
                                            storedPolicy = updated.storedValue
                                        } label: {
                                            Image(systemName: policy.allowsEditing(calendar.calendarIdentifier, writable: calendar.allowsContentModifications) ? "lock.open" : "lock")
                                        }
                                        .buttonStyle(.borderless)
                                        .disabled(policy.isLocked || !calendar.allowsContentModifications)
                                        .accessibilityLabel(!calendar.allowsContentModifications ? "Read-only calendar: \(calendar.title)" : "\(policy.unlockedCalendars.contains(calendar.calendarIdentifier) ? "Lock" : "Unlock") \(calendar.title)")
                                        .help(calendar.allowsContentModifications ? "Allow or prevent editing events in HomeBase" : "This calendar is read-only")
                                    }
                                }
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

