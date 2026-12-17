import Foundation
import Testing
@testable import NightLoop

@Suite("Right Now widget")
struct RightNowWidgetTests {
    @Test func cardProgressMatchesAppTiles() {
        func card(_ completed: Int, _ total: Int) -> WidgetCard {
            WidgetCard(id: "test", title: "Test", iconName: "sparkles", completed: completed, total: total, selectionID: nil)
        }
        #expect(card(0, 0).progress == 0)
        #expect(card(1, 2).progress == 0.5)
        #expect(card(1, 1).progress == 1)
        #expect(card(3, 2).progress == 1)
        #expect(card(-1, 2).progress == 0)
    }
    private var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = TimeZone(identifier: "America/Bogota")!
        return result
    }
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 12))! }
    private func activity(_ id: String, start: Double, end: Double) -> RightNowActivity {
        RightNowActivity(id: id, title: id, iconName: "book", startDate: now.addingTimeInterval(start), endDate: now.addingTimeInterval(end))
    }
    private func snapshot(_ activities: [RightNowActivity]) -> RightNowSnapshot {
        RightNowSnapshot(version: 1, updatedAt: now.addingTimeInterval(-3600), validUntil: now.addingTimeInterval(86400),
            timeZoneIdentifier: calendar.timeZone.identifier, calendarAvailable: true, activities: activities)
    }

    @Test func overlapsRemainBusyUntilBothEndAndThenBecomeFree() throws {
        let data = snapshot([activity("A", start: -600, end: 600), activity("B", start: -300, end: 1200), activity("Next", start: 1800, end: 2400)])
        #expect(data.state(at: now, calendar: calendar)?.current.count == 2)
        let later = try #require(data.state(at: now.addingTimeInterval(600), calendar: calendar))
        #expect(later.current.map(\.id) == ["B"])
        #expect(later.freeUntil == nil)
        let free = try #require(data.state(at: now.addingTimeInterval(1200), calendar: calendar))
        #expect(free.current.isEmpty)
        #expect(free.freeUntil == now.addingTimeInterval(1800))
        #expect(data.transitionDates(after: now, calendar: calendar).contains(now.addingTimeInterval(1200)))
    }

    @Test func expiredOrWrongTimeZoneDataDoesNotClaimFreeTime() {
        let data = snapshot([])
        #expect(data.state(at: data.validUntil, calendar: calendar) == nil)
        var other = calendar
        other.timeZone = TimeZone(secondsFromGMT: 0)!
        #expect(data.state(at: now, calendar: other) == nil)
        #expect(data.state(at: now, calendar: calendar)?.current.isEmpty == true)
    }

    @Test func snapshotRoundTripAndUnchangedDataAvoidsReload() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let data = snapshot([activity("Next", start: 600, end: 1200)])
        #expect(try RightNowSnapshotStore.write(data, to: url))
        #expect(try RightNowSnapshotStore.read(from: url) == data)
        #expect(try !RightNowSnapshotStore.write(data, to: url))
        var withCards = data
        withCards.cards = [WidgetCard(id: "hobby", title: "Read", iconName: "book", completed: 0, total: 1, selectionID: UUID())]
        withCards.cardsDate = now
        #expect(try RightNowSnapshotStore.write(withCards, to: url))
        #expect(try RightNowSnapshotStore.read(from: url).cards == withCards.cards)
    }

    @Test func deepLinksValidateAndRoundTrip() {
        let add = HomeBaseWidgetLink.timeline(on: now, addTask: true)
        #expect(HomeBaseWidgetLink.timelineDate(from: add) == now)
        #expect(HomeBaseWidgetLink.shouldAddTask(from: add))
        #expect(!HomeBaseWidgetLink.shouldAddTask(from: HomeBaseWidgetLink.timeline(on: now)))
        #expect(!HomeBaseWidgetLink.shouldAddTask(from: URL(string: "https://timeline?date=0&action=add-task")!))
        #expect(HomeBaseWidgetLink.timelineDate(from: HomeBaseWidgetLink.timeline(on: now)) == now)
        #expect(HomeBaseWidgetLink.timelineDate(from: URL(string: "homebase://timeline?date=nan")!) == nil)
        #expect(HomeBaseWidgetLink.timelineDate(from: URL(string: "https://timeline?date=0")!) == nil)
    }

    @Test func dayTimelineIncludesPastActivitiesAndKeepsCurrentActivityVisible() throws {
        let data = snapshot([
            activity("Past", start: -3600, end: -3000),
            activity("Recent", start: -1800, end: -1200),
            activity("Current", start: -600, end: 600),
            activity("Next", start: 1200, end: 1800),
            activity("Tomorrow", start: 86400, end: 87000)
        ])
        let rows = try #require(data.timelineActivities(at: now, limit: 3, calendar: calendar))
        #expect(rows.map(\.id) == ["Recent", "Current", "Next"])
        #expect(data.timelineActivities(at: now, limit: 0, calendar: calendar)?.isEmpty == true)
        #expect(data.timelineActivities(at: data.validUntil, limit: 3, calendar: calendar) == nil)
    }
}
