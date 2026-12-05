import SwiftUI

struct PlannerWeekStrip: View {
    let date: Date
    let select: (Date) -> Void
    @State private var paging: PlannerWeekPaging
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(date: Date, select: @escaping (Date) -> Void) {
        self.date = date
        self.select = select
        _paging = State(initialValue: PlannerWeekPaging(date: date))
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(paging.weeks, id: \.self) { week in
                        PlannerWeekPage(week: week, selectedDate: date, select: select)
                            .containerRelativeFrame(.horizontal)
                            .padding(.vertical, 9)
                            .id(week)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $paging.visibleWeek, anchor: .center)
            .frame(height: 76)
            .task {
                paging.reveal(date)
                if let week = paging.visibleWeek { proxy.scrollTo(week, anchor: .center) }
            }
            .onChange(of: paging.visibleWeek) { _, _ in
                if let selected = paging.selectedDate(relativeTo: date),
                   !Calendar.autoupdatingCurrent.isDate(selected, inSameDayAs: date) {
                    select(selected)
                }
            }
            .onChange(of: date) { _, newDate in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                    paging.reveal(newDate)
                    if let week = paging.visibleWeek { proxy.scrollTo(week, anchor: .center) }
                }
            }
        }
    }
}
