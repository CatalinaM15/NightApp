import SwiftData
import SwiftUI

struct DailyWeeklyHabitsView: View {
    @Query private var groups: [DailyCareStepGroup]
    let habits: [HabitWeekStat]

    var body: some View {
        let habitsByPeriod = Dictionary(grouping: habits) {
            DailyCareStepGroup.period(for: $0.id, in: groups)
        }
        VStack(spacing: 14) {
            ForEach(DailyCarePeriod.allCases) { period in
                if let habits = habitsByPeriod[period] {
                    DailyWeeklyPeriodView(period: period, habits: habits)
                }
            }
        }
    }
}
