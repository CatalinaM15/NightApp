import SwiftUI

struct PlannerDatePickerField: View {
    let title: String
    let components: DatePickerComponents
    @Binding var date: Date
    @State private var isPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.caption.weight(.medium)).foregroundStyle(JournalPalette.paperSecondaryInk)
            Button { isPresented = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: components == .date ? "calendar" : "clock")
                        .foregroundStyle(JournalPalette.plannerAccent)
                    Text(components == .date ? ScheduledTaskTimeInput.dateText(date) : ScheduledTaskTimeInput.timeText(date))
                        .monospacedDigit()
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(JournalPalette.paperInk)
                .background(JournalPalette.plannerCream, in: RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isPresented ? JournalPalette.plannerAccent : JournalPalette.plannerBorder, lineWidth: isPresented ? 2 : 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(components == .date ? date.formatted(date: .complete, time: .omitted) : date.formatted(date: .omitted, time: .shortened))
            .popover(isPresented: $isPresented) {
                VStack(alignment: .leading, spacing: 12) {
                    Text(title).font(.headline)
                    DatePicker(title, selection: $date, displayedComponents: components)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                    HStack {
                        Spacer()
                        Button("Done") { isPresented = false }
                            .keyboardShortcut(.defaultAction)
                    }
                }
                .padding(16)
                .foregroundStyle(Color.primary)
                .background(.background)
                .tint(JournalPalette.plannerAccent)
            }
        }
    }
}
