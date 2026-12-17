import SwiftUI
import WidgetKit

struct DayTimelineWidgetView: View {
    let entry: RightNowEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let allDay = entry.snapshot?.allDayTasks?.filter { Calendar.autoupdatingCurrent.isDate($0.startDate, inSameDayAs: entry.date) } ?? []
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("DAY TIMELINE").tracking(1)
                Spacer()
                Text(entry.date, format: .dateTime.weekday(.abbreviated).day())
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(JournalPalette.paperSecondaryInk)
            if let activities = entry.snapshot?.timelineActivities(at: entry.date, limit: family == .systemLarge ? 6 : allDay.isEmpty ? 3 : 2) {
                if !allDay.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(Array(allDay.prefix(2))) { task in
                            Text(task.title).font(.caption2).lineLimit(1)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(JournalPalette.plannerSheet, in: Capsule())
                        }
                        if allDay.count > 2 { Text("+\(allDay.count - 2)").font(.caption2) }
                    }
                    .accessibilityLabel("All day: \(allDay.map(\.title).joined(separator: ", "))")
                }
                if activities.isEmpty {
                    Spacer(minLength: 0)
                    Label("Nothing scheduled today", systemImage: "calendar")
                        .font(.headline)
                    Spacer(minLength: 0)
                } else {
                    VStack(spacing: 0) {
                        ForEach(activities) { activity in
                            row(activity)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if entry.snapshot?.calendarAvailable == false {
                    Text("Calendar not connected").font(.caption2)
                        .foregroundStyle(JournalPalette.paperSecondaryInk)
                }
            } else {
                Spacer(minLength: 0)
                Label("Open HomeBase", systemImage: "arrow.up.forward.app").font(.headline)
                Text("Refresh your schedule").font(.caption)
                Spacer(minLength: 0)
            }
        }
        .fontDesign(.rounded)
        .foregroundStyle(JournalPalette.paperInk)
    }

    private func row(_ activity: RightNowActivity) -> some View {
        let current = activity.startDate <= entry.date && activity.endDate > entry.date
        let ended = activity.endDate <= entry.date
        return HStack(spacing: 9) {
            Text(activity.startDate, style: .time)
                .font(.caption2.monospacedDigit())
                .frame(width: 62, alignment: .leading)
            Image(systemName: activity.iconName)
                .font(.system(size: 17))
                .background(Circle().fill(JournalPalette.plannerCream).frame(width: 25, height: 25))
                .frame(width: 25, height: family == .systemLarge ? 39 : 28)
                .background {
                    Rectangle().fill(JournalPalette.plannerBorder).frame(width: 1)
                }
                .accessibilityHidden(true)
            Text(activity.title).font(.caption.weight(current ? .bold : .regular))
                .lineLimit(1)
            Spacer(minLength: 0)
            if current {
                Text("Now").font(.caption2.weight(.semibold))
            }
        }
        .foregroundStyle(current ? JournalPalette.plannerAccent : ended ? JournalPalette.paperSecondaryInk : JournalPalette.paperInk)
        .accessibilityElement(children: .combine)
        .accessibilityValue(current ? "Scheduled now" : ended ? "Ended" : "Upcoming")
    }
}
