import SwiftUI

struct JournalProgressBar: View {
    let value: Double
    var tint: Color = JournalPalette.plannerAccent

    var body: some View {
        GeometryReader { geometry in
            Capsule().fill(JournalPalette.paperRule.opacity(0.22))
                .overlay(alignment: .leading) {
                    if value > 0 {
                        Capsule().fill(tint)
                            .frame(width: geometry.size.width * min(1, max(0, value)))
                    }
                }
        }
        .frame(height: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Progress")
        .accessibilityValue(value.formatted(.percent.precision(.fractionLength(0))))
    }
}
