import AppIntents
import SwiftUI
import WidgetKit

struct DailyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HomeBase.Daily", provider: RightNowProvider()) { entry in
            DailyWidgetView(entry: entry)
                .containerBackground(JournalPalette.plannerCream, for: .widget)
                .widgetURL(HomeBaseWidgetLink.page("daily", date: entry.date))
        }
        .configurationDisplayName("Daily")
        .description("Medicina, skincare, prep, ejercicio y agua.")
        .supportedFamilies([.systemSmall])
    }
}

struct DailyWidgetView: View {
    let entry: RightNowEntry

    private var items: [WidgetDaily] { entry.snapshot?.daily(on: entry.date) ?? [] }

    var body: some View {
        if items.isEmpty {
            Text("Abre HomeBase").font(.caption).foregroundStyle(JournalPalette.paperInk)
        } else {
            VStack(spacing: 8) {
                HStack(spacing: 8) { ForEach(items.prefix(3), id: \.kind) { circle($0) } }
                HStack(spacing: 8) { ForEach(items.dropFirst(3), id: \.kind) { circle($0) } }
            }
        }
    }

    @ViewBuilder private func circle(_ item: WidgetDaily) -> some View {
        Group {
            if item.step > 0 {
                Button(intent: DailyTapIntent(kind: item.kind)) { face(item) }
            } else {
                Button(intent: WidgetCompletionIntent(url: HomeBaseWidgetLink.daily(item.kind, date: entry.date))) { face(item) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .accessibilityValue(item.progress >= 1 ? "Hecho" : "Pendiente")
    }

    private func face(_ item: WidgetDaily) -> some View {
        ZStack {
            if item.progress >= 1 {
                Circle().fill(JournalPalette.paperCompletion)
            } else {
                Circle().fill(JournalPalette.plannerSheet)
                Circle().stroke(JournalPalette.plannerBorder, lineWidth: 1)
                Circle().inset(by: 1.5).trim(from: 0, to: item.progress)
                    .stroke(JournalPalette.paperCompletion, lineWidth: 3)
                    .rotationEffect(.degrees(item.startsAtBottom ? 90 : -90))
            }
            Image(systemName: item.iconName).font(.system(size: 17))
                .foregroundStyle(item.progress >= 1 ? JournalPalette.ink : JournalPalette.paperInk)
        }
        .frame(width: 40, height: 40)
    }
}
