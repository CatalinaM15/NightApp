import SwiftUI

/// Daily button: a soft circle, an arc while partly done, filled when done.
struct DailyHabitTile: View {
    let title: String
    let symbol: String
    var detail = ""
    /// 0...1 of the ring.
    let progress: Double
    /// Where the arc starts; -90° is the top.
    var start = Angle.degrees(-90)
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                circle
                Text(title).font(.body).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                if !detail.isEmpty {
                    Text(detail).font(.subheadline).foregroundStyle(JournalPalette.paperSecondaryInk)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityValue(progress >= 1 ? "Hecho" : detail.isEmpty ? "Pendiente" : detail)
    }

    private var circle: some View {
        ZStack {
            if progress >= 1 {
                Circle().fill(JournalPalette.paperCompletion)
            } else if progress > 0 {
                Circle().inset(by: 4).fill(JournalPalette.plannerSheet)
                Circle().inset(by: 1.5).trim(from: 0, to: progress)
                    .stroke(JournalPalette.paperCompletion, lineWidth: 3)
                    .rotationEffect(start)
            } else {
                Circle().fill(JournalPalette.plannerSheet)
            }
            Image(systemName: symbol).font(.system(size: 18))
                .foregroundStyle(progress >= 1 ? JournalPalette.ink : JournalPalette.paperInk)
        }
        .frame(width: 44, height: 44)
    }
}
