import Foundation
import CoreGraphics
import Testing
@testable import NightLoop

@Suite("Day timeline")
struct DayTimelineTests {
    @Test func leadingBlankRowIsHiddenWhileActivitiesAndInteriorGapsRemain() {
        let segments = DayTimelineLayout.segments(for: [item("first", start: 450, end: 465),
            item("second", start: 495, end: 540)], on: day, calendar: calendar)
        let visible = segments.filter { $0.isVisible(at: day, calendar: calendar) }
        #expect(visible.first?.id == "activity-first")
        #expect(visible.contains { $0.id == "gap-before-second" })
        #expect(visible.contains { $0.id == "activity-second" })
        #expect(segments.first?.id == "gap-before-first")
    }

    @Test func touchingActivitiesShareOneBoundaryLabelButGapsKeepBoth() {
        let groups = DayTimelineLayout.groups(in: DayTimelineLayout.segments(for: [
            item("first", start: 450, end: 465), item("second", start: 465, end: 510),
            item("later", start: 540, end: 600)], on: day, calendar: calendar))
        #expect(DayTimelineLayout.sharedEndBoundaryIDs(in: groups) == ["group-activity-first"])
        let overlapping = DayTimelineLayout.groups(in: DayTimelineLayout.segments(for: [
            item("first", start: 450, end: 480), item("overlap", start: 460, end: 490),
            item("next", start: 490, end: 510)], on: day, calendar: calendar))
        #expect(DayTimelineLayout.sharedEndBoundaryIDs(in: overlapping) == ["group-activity-first"])
    }

    @Test func freeTimeTextIsHiddenBeforeFirstActivityButVisibleBetweenActivities() throws {
        let segments = DayTimelineLayout.segments(for: [item("first", start: 600, end: 660),
            item("second", start: 780, end: 840)], on: day, calendar: calendar)
        let leading = try #require(segments.first { $0.item == nil })
        #expect(!leading.showsFreeTime(at: day, calendar: calendar))
        #expect(!leading.showsFreeTime(at: day.addingTimeInterval(9 * 3600), calendar: calendar))
        let between = try #require(segments.first { $0.item == nil && $0.startDate == day.addingTimeInterval(660 * 60) })
        #expect(between.showsFreeTime(at: day, calendar: calendar))
    }

    @Test func freeTimeTextDisappearsAtTenPMIncludingOngoingGaps() {
        let gap = DayTimelineSegment(id: "evening", item: nil, startDate: day.addingTimeInterval(21 * 3600),
            endDate: day.addingTimeInterval(24 * 3600), overlapsPrevious: false)
        #expect(gap.showsFreeTime(at: day.addingTimeInterval(22 * 3600 - 1), calendar: calendar))
        #expect(!gap.showsFreeTime(at: day.addingTimeInterval(22 * 3600), calendar: calendar))
        let late = DayTimelineSegment(id: "late", item: nil, startDate: day.addingTimeInterval(22 * 3600),
            endDate: day.addingTimeInterval(24 * 3600), overlapsPrevious: false)
        #expect(!late.showsFreeTime(at: day, calendar: calendar))
    }

    @Test func addTaskButtonsRequireAnHourInsideDaytimeHours() {
        func gap(_ start: Int, _ end: Int) -> DayTimelineSegment {
            DayTimelineSegment(id: "gap", item: nil, startDate: day.addingTimeInterval(Double(start) * 60),
                endDate: day.addingTimeInterval(Double(end) * 60), overlapsPrevious: false)
        }
        #expect(gap(360, 420).offersAddTask(at: day, calendar: calendar))
        #expect(gap(1260, 1320).offersAddTask(at: day, calendar: calendar))
        #expect(!gap(600, 659).offersAddTask(at: day, calendar: calendar))
        #expect(!gap(359, 480).offersAddTask(at: day, calendar: calendar))
        #expect(!gap(1260, 1321).offersAddTask(at: day, calendar: calendar))
        #expect(!gap(1380, 1440).offersAddTask(at: day, calendar: calendar))
        #expect(!gap(600, 690).offersAddTask(at: day.addingTimeInterval(631 * 60), calendar: calendar))
    }

    @Test func overlapsShareOneTimeRangeAndKeepIndependentBubbleBounds() throws {
        let segments = DayTimelineLayout.segments(for: [item("first", start: 600, end: 630),
            item("second", start: 605, end: 635), item("third", start: 634, end: 650),
            item("touching", start: 650, end: 665)], on: day, calendar: calendar)
        let groups = DayTimelineLayout.groups(in: segments)
        let overlap = try #require(groups.first { $0.isOverlapping })
        #expect(overlap.segments.compactMap { $0.item?.id } == ["first", "second", "third"])
        #expect(overlap.range.startDate == day.addingTimeInterval(600 * 60))
        #expect(overlap.range.endDate == day.addingTimeInterval(650 * 60))
        #expect(groups.filter(\.isOverlapping).count == 1)
        for (previous, next) in zip(groups, groups.dropFirst()) {
            #expect(previous.range.endDate <= next.range.startDate)
        }
        for segment in overlap.segments {
            let bounds = overlap.bubbleBounds(for: segment, height: overlap.height)
            #expect(bounds.top >= 0)
            #expect(bounds.height >= 46)
            #expect(bounds.top + bounds.height <= overlap.height + 0.001)
        }
        let first = overlap.bubbleBounds(for: overlap.segments[0], height: overlap.height)
        let second = overlap.bubbleBounds(for: overlap.segments[1], height: overlap.height)
        #expect(first.top < second.top)
        #expect(first.top + first.height > second.top)
        #expect(DayTimelineLayout.groups(in: []).isEmpty)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
    private var day: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 4))! }

    private func item(_ id: String, start: Double, end: Double) -> DayTimelineItem {
        DayTimelineItem(id: id, title: id, iconName: "book", startDate: day.addingTimeInterval(start * 60),
            endDate: day.addingTimeInterval(end * 60), subtitle: "")
    }

    @Test func fillsByElapsedTimeAndClampsOutsideTheActivity() throws {
        let task = item("reading", start: 600, end: 660)
        let segment = try #require(DayTimelineLayout.segments(for: [task], on: day, calendar: calendar).first { $0.item != nil })
        #expect(segment.progress(at: day.addingTimeInterval(599 * 60)) == 0)
        #expect(segment.progress(at: day.addingTimeInterval(601 * 60)) == 1.0 / 60)
        #expect(segment.progress(at: day.addingTimeInterval(630 * 60)) == 0.5)
        #expect(segment.progress(at: day.addingTimeInterval(660 * 60)) == 1)
        #expect(segment.progress(at: day.addingTimeInterval(700 * 60)) == 1)
        #expect(!segment.contains(task.endDate))
    }

    @Test func sortsActivitiesAndPreservesRealGapsWhileCompressingTheirHeight() throws {
        let segments = DayTimelineLayout.segments(for: [item("late", start: 1200, end: 1260), item("early", start: 600, end: 615)], on: day, calendar: calendar)
        #expect(segments.compactMap { $0.item?.id } == ["early", "late"])
        let gap = try #require(segments.first { $0.id == "gap-before-late" })
        #expect(gap.duration == 585 * 60)
        #expect(gap.height == 104)
        #expect(segments.filter { $0.item == nil }.allSatisfy { $0.duration > 0 })
    }

    @Test func overlapsUseTheLatestEndRatherThanCreatingFalseBreaks() {
        let segments = DayTimelineLayout.segments(for: [item("long", start: 600, end: 720), item("inside", start: 630, end: 660), item("next", start: 690, end: 750)], on: day, calendar: calendar)
        #expect(segments.filter { $0.item == nil }.count == 2)
        #expect(segments.filter { $0.overlapsPrevious }.compactMap { $0.item?.id } == ["inside", "next"])
    }

    @Test func touchingActivitiesHaveNoGapAndInvalidIntervalsAreIgnored() {
        let segments = DayTimelineLayout.segments(for: [item("first", start: 600, end: 660), item("second", start: 660, end: 720), item("zero", start: 700, end: 700), item("backwards", start: 700, end: 690)], on: day, calendar: calendar)
        #expect(segments.compactMap { $0.item?.id } == ["first", "second"])
        #expect(segments.filter { $0.item == nil }.count == 2)
    }

    @Test func clipsCrossMidnightActivitiesAndExcludesOtherDays() throws {
        let segments = DayTimelineLayout.segments(for: [item("overnight", start: -60, end: 60), item("tomorrow", start: 1440, end: 1500)], on: day, calendar: calendar)
        let first = try #require(segments.first)
        #expect(first.item?.id == "overnight")
        #expect(first.startDate == day)
        #expect(first.duration == 3600)
        #expect(first.progress(at: day.addingTimeInterval(1800)) == 0.5)
        #expect(segments.compactMap { $0.item?.id } == ["overnight"])
    }

    @Test func selectsCurrentActivityOrGapAfterWakeWithoutStoredProgress() throws {
        let segments = DayTimelineLayout.segments(for: [item("task", start: 600, end: 660)], on: day, calendar: calendar)
        #expect(DayTimelineLayout.currentSegmentID(in: segments, at: day.addingTimeInterval(630 * 60)) == "activity-task")
        #expect(DayTimelineLayout.currentSegmentID(in: segments, at: day.addingTimeInterval(700 * 60)) == "gap-end")
        #expect(DayTimelineLayout.currentSegmentID(in: segments, at: day.addingTimeInterval(1440 * 60)) == nil)
    }

    @Test func emptyDaysRespectDaylightSavingBoundaries() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        let spring = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let autumn = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let springSegment = try #require(DayTimelineLayout.segments(for: [], on: spring, calendar: calendar).first)
        let autumnSegment = try #require(DayTimelineLayout.segments(for: [], on: autumn, calendar: calendar).first)
        #expect(springSegment.duration == 23.0 * 3600)
        #expect(autumnSegment.duration == 25.0 * 3600)
    }

    @Test func appointmentsExcludeAllDayEventsWithoutChangingNightAgenda() {
        let color = CalendarColorComponents(red: 0, green: 0, blue: 0, alpha: 1)
        func event(_ id: String, allDay: Bool) -> NightLoopCalendarEvent {
            NightLoopCalendarEvent(id: id, title: id, startDate: day, endDate: day.addingTimeInterval(3600), isAllDay: allDay, calendarTitle: "Home", calendarColor: color)
        }
        let events = [event("all-day", allDay: true), event("appointment", allDay: false)]
        #expect(DayTimelineItem.appointments(events).map(\.id) == ["appointment"])
        #expect(events.count == 2)
    }

    @Test func bubblesUseAMinimumSizeThenAConsistentDurationScale() throws {
        func segment(_ minutes: Double) throws -> DayTimelineSegment {
            try #require(DayTimelineLayout.segments(for: [item("task", start: 600, end: 600 + minutes)], on: day, calendar: calendar).first { $0.item != nil })
        }
        #expect(try segment(11).height == 46)
        #expect(try segment(30).height == 56)
        #expect(try segment(60).height == 112)
        #expect(try segment(120).height == 224)
    }

    @Test func pastGapsDisappearWhilePastTasksAndFutureGapsStayVisible() throws {
        let segments = DayTimelineLayout.segments(for: [item("task", start: 600, end: 660)], on: day, calendar: calendar)
        let during = day.addingTimeInterval(630 * 60)
        #expect(segments.filter { $0.isVisible(at: during) }.map(\.id) == ["activity-task", "gap-end"])
        let after = day.addingTimeInterval(700 * 60)
        #expect(segments.filter { $0.isVisible(at: after) }.map(\.id) == ["activity-task", "gap-end"])
    }

    @Test func gapDurationShowsTheTotalBeforeItStartsAndOnlyTheRemainderDuringIt() {
        let start = day.addingTimeInterval((21 * 60 + 31) * 60)
        let gap = DayTimelineSegment(id: "gap", item: nil, startDate: start,
            endDate: start.addingTimeInterval(138 * 60), overlapsPrevious: false)
        #expect(gap.freeDuration(at: start.addingTimeInterval(-3600)) == 138 * 60)
        #expect(gap.freeDuration(at: start) == 138 * 60)
        #expect(gap.freeDuration(at: start.addingTimeInterval(2 * 60)) == 136 * 60)
        #expect(gap.freeDuration(at: gap.endDate.addingTimeInterval(60)) == 0)
    }

    @Test func activeGapPrefillsTheNextFiveMinuteBoundaryAndFitsTheDuration() throws {
        let start = day.addingTimeInterval((21 * 60 + 31) * 60)
        let gap = DayTimelineSegment(id: "gap", item: nil, startDate: start,
            endDate: day.addingTimeInterval((21 * 60 + 49) * 60), overlapsPrevious: false)
        let now = day.addingTimeInterval((21 * 60 + 36) * 60)
        let draft = try #require(gap.taskDraft(at: now, calendar: calendar))
        #expect(draft.startDate == day.addingTimeInterval((21 * 60 + 40) * 60))
        #expect(draft.durationMinutes == 9)
        #expect(gap.taskDraft(at: gap.endDate.addingTimeInterval(-60), calendar: calendar) == nil)
    }

    @Test func futureGapPrefillsItsExactStartOnTheSelectedDay() throws {
        let start = day.addingTimeInterval(36 * 3600 + 31 * 60)
        let gap = DayTimelineSegment(id: "future", item: nil, startDate: start,
            endDate: start.addingTimeInterval(3600), overlapsPrevious: false)
        let draft = try #require(gap.taskDraft(at: day, calendar: calendar))
        #expect(draft.startDate == start)
        #expect(draft.durationMinutes == 30)
    }

    @Test func roundingRespectsExactBoundariesSecondsAndMidnight() throws {
        let start = day.addingTimeInterval(23 * 3600)
        let gap = DayTimelineSegment(id: "night", item: nil, startDate: start,
            endDate: day.addingTimeInterval(24 * 3600), overlapsPrevious: false)
        let exact = day.addingTimeInterval((23 * 60 + 35) * 60)
        #expect(gap.taskDraft(at: exact, calendar: calendar)?.startDate == exact)
        #expect(gap.taskDraft(at: exact.addingTimeInterval(1), calendar: calendar)?.startDate == exact.addingTimeInterval(300))
        #expect(gap.taskDraft(at: gap.endDate.addingTimeInterval(-120), calendar: calendar) == nil)
    }


}
