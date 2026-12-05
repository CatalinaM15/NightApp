import SwiftUI

struct LeatherJournalBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [JournalPalette.leatherTop, JournalPalette.leatherBottom],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if !reduceTransparency {
                Image("LeatherGrain")
                    .resizable()
                    .scaledToFill()
                    .blendMode(.softLight)
                    .opacity(0.07)
            }

            LinearGradient(
                colors: [.white.opacity(reduceTransparency ? 0 : 0.035), .clear, .black.opacity(0.12)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct JournalCardModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background(
                JournalPalette.cardOpaque,
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(JournalPalette.timePickerCream.opacity(0.3), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(reduceTransparency ? 0 : 0.05), radius: 3, y: 2)
    }
}

struct JournalIconButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 28, minHeight: 28)
            .contentShape(Rectangle())
            .foregroundStyle(configuration.isPressed ? JournalPalette.paperInk.opacity(0.6) : JournalPalette.paperInk)
            .background(isHovered ? JournalPalette.plannerAccent.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 8))
            .onHover { isHovered = $0 }
    }
}

struct JournalActionButtonStyle: ButtonStyle {
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .padding(.horizontal, 12)
            .frame(minHeight: 30)
            .foregroundStyle(JournalPalette.plannerAccent)
            .background(JournalPalette.timePickerCream.opacity(isHovered ? 1 : 0.8), in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .onHover { isHovered = $0 }
    }
}

extension View {
    func journalCard() -> some View { modifier(JournalCardModifier()) }
}
