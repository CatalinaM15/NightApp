import SwiftUI

/// The popover behind the red icon beside Daily: yesterday was never closed.
struct OpenDayCard: View {
    let day: Date
    let done: Int
    let total: Int
    let review: () -> Void
    let leave: () -> Void

    private var dayTitle: String {
        let text = day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "es")))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "moon.zzz.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(JournalPalette.plannerAccent)
                    .frame(width: 38, height: 38)
                    .background(JournalPalette.plannerAccent.opacity(0.1), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ayer quedó abierto").font(.system(.headline, design: .rounded))
                    Text(dayTitle)
                        .font(.subheadline).foregroundStyle(JournalPalette.paperSecondaryInk)
                }
            }
            if total > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    JournalProgressBar(value: Double(done) / Double(total))
                    Text("\(done) de \(total) marcados").font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                }
                .accessibilityElement(children: .combine)
            }
            Text("Si lo dejas así, llega a LifePlanner como sin registro, no como un día fallido.")
                .font(.caption).foregroundStyle(JournalPalette.paperSecondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 6) {
                Button(action: review) {
                    Label("Revisar y cerrar ayer", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                }
                .buttonStyle(PlannerPillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
                Button("Dejar sin registro", action: leave)
                    .buttonStyle(.plain).font(.subheadline)
                    .foregroundStyle(JournalPalette.paperSecondaryInk)
                    .frame(maxWidth: .infinity, minHeight: 28)
            }
        }
        .padding(18)
        .frame(width: 280)
        .foregroundStyle(JournalPalette.paperInk)
        .background(JournalPalette.plannerCream)
        .presentationBackground(JournalPalette.plannerCream)
    }
}
