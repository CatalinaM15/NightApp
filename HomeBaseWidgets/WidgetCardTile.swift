import SwiftUI

struct WidgetCardTile: View {
    let card: WidgetCard

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(JournalPalette.timePickerCream.opacity(0.55))
            RoundedRectangle(cornerRadius: 9).fill(JournalPalette.raised.opacity(card.progress))
            if card.total == 0 {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(JournalPalette.paperRule.opacity(0.5), style: StrokeStyle(lineWidth: 0.7, dash: [3]))
            }
            VStack(spacing: 8) {
                Image(systemName: card.iconName).font(.body)
                Text(card.title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 3)
            .foregroundStyle(card.progress >= 0.55 ? JournalPalette.ink : JournalPalette.paperInk)
        }
        .frame(maxWidth: .infinity, minHeight: 98)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.title)
        .accessibilityValue("\(Int((card.progress * 100).rounded())) percent complete")
    }
}
