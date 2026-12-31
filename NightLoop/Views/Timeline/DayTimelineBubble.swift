import SwiftUI

struct DayTimelineBubble: View {
    let segment: DayTimelineSegment
    let now: Date
    var width: Double = 46
    var height: Double? = nil
    var showsIcon = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let progress = segment.progress(at: now)
        let bubbleHeight = height ?? segment.height
        ZStack {
            JournalPalette.timelineRemaining
            if segment.item?.dayMarker != nil {
                JournalPalette.dayMarker
            } else if progress >= 1 {
                JournalPalette.plannerAccent
            } else if progress > 0 {
                LinearGradient(stops: [
                    .init(color: JournalPalette.plannerAccent, location: 0),
                    .init(color: JournalPalette.plannerAccent, location: max(0, progress - 5 / bubbleHeight)),
                    .init(color: .clear, location: min(1, progress + 5 / bubbleHeight)),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            if showsIcon, let item = segment.item {
                Image(systemName: item.iconName)
                    .font(.system(size: width < 40 ? 16 : 22, weight: .regular))
                    .foregroundStyle(progress >= 0.5 || item.dayMarker != nil ? JournalPalette.timePickerCream : JournalPalette.plannerAccent)
            }
        }
        .frame(width: width, height: bubbleHeight)
        .clipShape(Capsule())
        .anchorPreference(key: TimelineBubbleBoundsKey.self, value: .bounds) { [segment.id: $0] }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: progress)
        .accessibilityHidden(true)
    }
}
