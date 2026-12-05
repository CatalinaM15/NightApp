import SwiftUI

struct JournalCompletionStyle: ToggleStyle {
    let title: String
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            Button {
                configuration.isOn.toggle()
            } label: {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(configuration.isOn ? JournalPalette.paperCompletion : JournalPalette.paperSecondaryInk)
                    .frame(minWidth: 28, minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(configuration.isOn ? "Uncheck \(title)" : "Complete \(title)")
            .accessibilityValue(configuration.isOn ? "Completed" : "Incomplete")
            .help(configuration.isOn ? "Completed: \(title)" : "Complete \(title)")
            configuration.label
        }
        .accessibilityElement(children: .contain)
    }
}
