import SwiftUI

struct ComingUpItemRow: View {
    let item: MaintenanceItem
    let appointment: DoctorAppointment?
    let date: Date
    let open: () -> Void
    @State private var isHovered = false

    private var days: Int? { item.comingUpDays(on: date, appointments: appointment.map { [$0] } ?? []) }
    private var referenceDate: Date { Calendar.autoupdatingCurrent.isDateInToday(date) ? .now : date }
    private var awaitingConfirmation: Bool { appointment.map { $0.start < referenceDate } ?? false }
    private var isUrgent: Bool { awaitingConfirmation || (days.map { $0 <= 0 } ?? false) }

    private var timing: String {
        if awaitingConfirmation { return "Confirm visit" }
        guard let days else { return "" }
        if days < 0 { return "\(-days) day\(days == -1 ? "" : "s") overdue" }
        if days == 0 { return "Today" }
        if days == 1 { return "Tomorrow" }
        return "In \(days) days"
    }

    private var detail: String {
        if let appointment {
            return appointment.start.formatted(date: .abbreviated, time: .shortened)
        }
        return MaintenanceFrequency(rawValue: item.frequency)?.title ?? ""
    }

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        information
                        Spacer(minLength: 8)
                        timingLabel.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        information
                        timingLabel
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(JournalPalette.plannerAccent.opacity(isHovered ? 1 : 0.5))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Open \(MaintenanceKind(rawValue: item.kind)?.title ?? "maintenance")")
        .help("Open \(item.title) in \(MaintenanceKind(rawValue: item.kind)?.title ?? "maintenance")")
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(item.title)
                .font(.callout.weight(.medium))
                .foregroundStyle(isHovered ? JournalPalette.plannerAccent : JournalPalette.paperInk)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.caption)
                .foregroundStyle(JournalPalette.paperSecondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var timingLabel: some View {
        Label(timing, systemImage: awaitingConfirmation ? "checkmark.bubble" : isUrgent ? "clock.badge.exclamationmark" : "calendar")
            .font(.caption.weight(isUrgent ? .semibold : .regular))
            .foregroundStyle(isUrgent ? JournalPalette.plannerAccent : JournalPalette.paperSecondaryInk)
    }
}
