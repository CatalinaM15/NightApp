import SwiftUI
import WidgetKit

struct TodaysCardsWidgetView: View {
    let entry: RightNowEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Today’s Cards", systemImage: "sparkles").font(.system(.subheadline, design: .rounded, weight: .semibold))
            if entry.state != nil, let date = entry.snapshot?.cardsDate,
               Calendar.autoupdatingCurrent.isDate(date, inSameDayAs: entry.date), let cards = entry.snapshot?.cards {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                    ForEach(cards) { card in tile(card) }
                }
            } else { Text("Open HomeBase to refresh today’s cards").font(.caption) }
            Spacer(minLength: 0)
        }.fontDesign(.rounded).foregroundStyle(JournalPalette.paperInk)
    }

    private func tile(_ card: WidgetCard) -> some View {
        Group {
            if let id = card.selectionID {
                Button(intent: WidgetCompletionIntent(url: HomeBaseWidgetLink.page("cards", id: id, complete: card.completed == 0, date: entry.date))) {
                    WidgetCardTile(card: card)
                }.buttonStyle(.plain).accessibilityLabel("\(card.completed > 0 ? "Uncheck" : "Complete") \(card.title)")
            } else {
                Link(destination: HomeBaseWidgetLink.page("cards", date: entry.date)) {
                    WidgetCardTile(card: card)
                }.accessibilityLabel("Open \(card.title)")
            }
        }
    }
}
