import SwiftUI

struct PlannerTimeColumn: View {
    let title: String
    let values: [Int]
    let selected: Int
    let select: (Int) -> Void
    @State private var hovered: Int?

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(values, id: \.self) { value in
                            Button { select(value) } label: {
                                Text(String(format: "%02d", value)).monospacedDigit()
                                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                                    .foregroundStyle(selected == value ? JournalPalette.timePickerCream : JournalPalette.paperInk)
                                    .background(selected == value ? JournalPalette.plannerAccent : JournalPalette.plannerAccent.opacity(hovered == value ? 0.08 : 0), in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .onHover { hovered = $0 ? value : nil }
                            .accessibilityLabel("\(title) \(value)")
                            .accessibilityAddTraits(selected == value ? .isSelected : [])
                            .id(value)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .task(id: values) { proxy.scrollTo(selected, anchor: .center) }
            }
        }
    }
}
