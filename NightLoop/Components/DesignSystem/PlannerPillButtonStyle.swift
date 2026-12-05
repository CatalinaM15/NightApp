import SwiftUI

struct PlannerPillButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .foregroundStyle(prominent ? JournalPalette.plannerCream : JournalPalette.paperInk)
            .background(prominent ? JournalPalette.plannerAccent : JournalPalette.plannerCream, in: Capsule())
            .shadow(color: JournalPalette.paperInk.opacity(0.12), radius: 5, y: 2)
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.75 : 1)
    }
}
