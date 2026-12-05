import SwiftUI

struct DayTimelineNowMarker: View {
    let date: Date

    var body: some View {
        Text(date, style: .time)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(JournalPalette.plannerAccent)
            .accessibilityLabel("Current time \(date.formatted(date: .omitted, time: .shortened))")
    }
}
