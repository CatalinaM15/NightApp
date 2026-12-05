import SwiftUI

struct JournalCompletionStyle: ToggleStyle {
    let title: String
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            Button {
                configuration.isOn.toggle()
            } label: {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(configuration.isOn ? JournalPalette.paperCompletion : JournalPalette.paperSecondaryInk)
                    .frame(minWidth: 28, minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(configuration.isOn ? "Uncheck \(title)" : "Complete \(title)")
            .accessibilityValue(configuration.isOn ? "Completed" : "Incomplete")
            configuration.label
        }
        .accessibilityElement(children: .contain)
    }
}
