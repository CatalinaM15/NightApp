import SwiftUI

struct ComingUpSectionView: View {
    let items: [MaintenanceItem]
    let appointments: [DoctorAppointment]
    let date: Date
    @Binding var isExpanded: Bool
    let openMaintenance: (MaintenanceKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { isExpanded.toggle() } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Coming Up", systemImage: "calendar.badge.clock")
                            .font(JournalTypography.sectionTitle)
                        Text("Overdue and the next 5 days")
                            .font(.caption)
                            .foregroundStyle(JournalPalette.paperSecondaryInk)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(JournalPalette.plannerAccent)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityHint("Show or hide upcoming maintenance")
            .help(isExpanded ? "Collapse Coming Up" : "Expand Coming Up")

            if isExpanded {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(MaintenanceKind.allCases) { kind in
                        let entries = items.filter { $0.kind == kind.rawValue }
                        if !entries.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Label(kind.title, systemImage: kind.iconName)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(JournalPalette.paperSecondaryInk)
                                    .accessibilityAddTraits(.isHeader)
                                ForEach(entries) { item in
                                    ComingUpItemRow(item: item,
                                        appointment: appointments.first { $0.itemID == item.id },
                                        date: date, open: { openMaintenance(kind) })
                                    if item.id != entries.last?.id {
                                        Rectangle()
                                            .fill(JournalPalette.paperRule.opacity(0.3))
                                            .frame(height: 0.5)
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 18)
            }
        }
        .padding(16)
        .foregroundStyle(JournalPalette.paperInk)
        .journalCard()
    }
}
