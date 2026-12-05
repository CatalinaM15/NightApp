import SwiftUI

struct PlannerTextField: View {
    let title: String
    let prompt: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(JournalPalette.paperSecondaryInk)
            TextField(title, text: $text, prompt: Text(prompt).foregroundStyle(JournalPalette.paperSecondaryInk))
                .textFieldStyle(.plain)
                .focused($isFocused)
                .focusEffectDisabled()
                .padding(12)
                .foregroundStyle(JournalPalette.paperInk)
                .background(JournalPalette.plannerCream, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isFocused ? JournalPalette.plannerAccent : JournalPalette.plannerBorder, lineWidth: isFocused ? 2 : 1)
                        .allowsHitTesting(false)
                }
        }
        .tint(JournalPalette.plannerAccent)
    }
}
