import SwiftUI

struct RightNowWidgetView: View {
    let entry: RightNowEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("RIGHT NOW").font(.caption2.weight(.semibold)).tracking(1)
                .foregroundStyle(JournalPalette.paperSecondaryInk)
            if let state = entry.state {
                Image(systemName: state.current.first?.iconName ?? (state.freeUntil != nil ? "circle.dotted" : "moon.stars"))
                    .font(.system(size: 29, weight: .regular))
                    .foregroundStyle(JournalPalette.plannerAccent)
                    .accessibilityHidden(true)
                if let current = state.current.first {
                    Text(current.title).font(.headline).lineLimit(2)
                    if state.current.count > 1 {
                        Text("+\(state.current.count - 1) overlapping").font(.caption)
                    } else {
                        Text("Until \(current.endDate.formatted(date: .omitted, time: .shortened))").font(.caption)
                    }
                } else if let until = state.freeUntil {
                    Text(state.calendarAvailable ? "Free time" : "Task-free time").font(.headline)
                    Text(timerInterval: entry.date...until, countsDown: true)
                        .font(.subheadline.monospacedDigit())
                        .accessibilityLabel("Time until next activity")
                } else {
                    Text(state.calendarAvailable ? "Rest of today open" : "No more tasks today").font(.headline).lineLimit(2)
                }
                Spacer(minLength: 0)
                if let next = state.next {
                    HStack(spacing: 5) {
                        Image(systemName: next.iconName).accessibilityHidden(true)
                        Text(next.title).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(next.startDate, style: .time).fixedSize()
                    }.font(.caption2)
                } else if !state.calendarAvailable {
                    Text("Calendar not connected").font(.caption2)
                }
            } else {
                Image(systemName: "arrow.up.forward.app").font(.system(size: 29)).accessibilityHidden(true)
                Text("Open HomeBase").font(.headline)
                Text("Refresh your schedule").font(.caption)
                Spacer(minLength: 0)
            }
        }
        .fontDesign(.rounded)
        .foregroundStyle(JournalPalette.paperInk)
    }
}
