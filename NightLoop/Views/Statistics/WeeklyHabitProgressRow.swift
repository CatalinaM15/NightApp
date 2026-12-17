import SwiftUI

struct WeeklyHabitProgressRow: View {
    let habit: HabitWeekStat

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    title.fixedSize()
                    Spacer(minLength: 0)
                    count.fixedSize()
                    HabitWeekDots(days: habit.days).fixedSize()
                }
                VStack(alignment: .leading, spacing: 4) {
                    title
                    HStack(spacing: 10) {
                        HabitWeekDots(days: habit.days)
                        count
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(habit.name)
            .font(.subheadline)
    }

    private var count: some View {
        Text("\(habit.completedDays) of \(habit.scheduledDays) days")
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(JournalPalette.paperSecondaryInk)
    }
}

/// Monday to Sunday: filled = done, ring = missed, dash = not scheduled, faint ring = still ahead. Shape, not only color, tells them apart.
struct HabitWeekDots: View {
    let days: [HabitDay]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(days) { day in
                dot(day.state)
                    .frame(width: 10, height: 10)
                    .help("\(day.date.formatted(.dateTime.weekday(.wide))): \(name(day.state))")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Days")
        .accessibilityValue(summary)
    }

    @ViewBuilder private func dot(_ state: HabitDay.State) -> some View {
        switch state {
        case .done: Circle().fill(JournalPalette.raised)
        case .missed: Circle().strokeBorder(JournalPalette.raised, lineWidth: 1.5)
        case .off: Capsule().fill(JournalPalette.trackRule).frame(width: 6, height: 2)
        case .upcoming: Circle().strokeBorder(JournalPalette.trackRule, lineWidth: 1)
        }
    }

    private func name(_ state: HabitDay.State) -> String {
        switch state {
        case .done: "done"
        case .missed: "missed"
        case .off: "not scheduled"
        case .upcoming: "upcoming"
        }
    }

    private var summary: String {
        let done = days.filter { $0.state == .done }.map { $0.date.formatted(.dateTime.weekday(.wide)) }
        let missed = days.filter { $0.state == .missed }.map { $0.date.formatted(.dateTime.weekday(.wide)) }
        return [done.isEmpty ? nil : "Done " + done.formatted(.list(type: .and)),
                missed.isEmpty ? nil : "missed " + missed.formatted(.list(type: .and))]
            .compactMap { $0 }.joined(separator: ", ")
    }
}
