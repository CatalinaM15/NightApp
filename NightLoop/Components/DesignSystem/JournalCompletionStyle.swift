import SwiftUI

struct JournalCompletionStyle: ToggleStyle {
    let title: String
    var overdue = false
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            Button {
                configuration.isOn.toggle()
            } label: {
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(configuration.isOn ? JournalPalette.paperCompletion : JournalPalette.paperSecondaryInk)
                    .overlay {
                        if overdue && !configuration.isOn {
                            Circle().fill(JournalPalette.plannerAccent).frame(width: 5, height: 5)
                        }
                    }
                    .frame(minWidth: 28, minHeight: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(configuration.isOn ? "Uncheck \(title)" : "Complete \(title)")
            .accessibilityValue(configuration.isOn ? "Completed" : overdue ? "Overdue" : "Incomplete")
            .help(configuration.isOn ? "Completed: \(title)" : "Complete \(title)")
            configuration.label
        }
        .accessibilityElement(children: .contain)
    }
}
