import SwiftUI

struct PlannerViewSwitcherStyle: ButtonStyle {
    let isActive: Bool
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .frame(width: 34, height: 34)
            .foregroundStyle(JournalPalette.plannerAccent)
            .background(isActive ? JournalPalette.timePickerCream : JournalPalette.cardOpaque, in: Circle())
            .overlay { Circle().stroke(isActive ? JournalPalette.headerGold : .clear, lineWidth: 1.5) }
            .shadow(color: JournalPalette.timePickerCream.opacity(isActive ? 0.22 : 0), radius: 6)
            .scaleEffect(isHovered && !reduceMotion ? 1.05 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: isHovered)
            .onHover { isHovered = $0 }
    }
}
