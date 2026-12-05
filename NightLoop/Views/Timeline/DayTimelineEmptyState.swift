import SwiftUI

struct DayTimelineEmptyState: View {
    let date: Date
    let now: Date

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 24)
            Image(systemName: "moon.stars")
                .font(.largeTitle.weight(.ultraLight))
                .foregroundStyle(JournalPalette.paperSecondaryInk)
                .accessibilityHidden(true)
            Text("No timed activities for this day.")
                .font(.headline).multilineTextAlignment(.center)
            Text("Add a task to give your day a little rhythm.")
                .font(.subheadline).foregroundStyle(JournalPalette.paperSecondaryInk)
                .multilineTextAlignment(.center)
            if Calendar.autoupdatingCurrent.isDate(date, inSameDayAs: now) {
                DayTimelineNowMarker(date: now).padding(.top, 14)
            }
            Spacer(minLength: 24)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
