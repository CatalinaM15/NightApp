import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Daily widget")
struct DailyWidgetTests {
    private var noon: Date { Calendar.autoupdatingCurrent.date(bySettingHour: 12, minute: 0, second: 0, of: .now)! }

    @Test func tapsMarkWhatTheAppWouldMark() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        try TodayCardsStore.bootstrap(in: context)
        let routine = try #require(try context.fetch(FetchDescriptor<Routine>()).first { $0.cardSlot == 4 })
        try DailyBaseStore.ensure(routine, on: noon, in: context)
        func state() throws -> DailyWidgetState { try #require(try DailyWidgetState(context: context, date: noon)) }
        func progress(_ kind: String) throws -> Double? { try state().items().first { $0.kind == kind }?.progress }

        try state().tap("medicine", at: noon)
        #expect(try progress("medicine") == 0.5)
        try state().tap("medicine", at: noon)
        #expect(try progress("medicine") == 1)
        try state().tap("medicine", at: noon)
        #expect(try progress("medicine") == 0)

        for _ in 0..<9 { try state().tap("water", at: noon) }
        #expect(try progress("water") == 1)

        let url = HomeBaseWidgetLink.daily("prep", date: noon)
        try WidgetCompletionHandler.apply(url, in: context, now: noon)
        #expect(try progress("prep") == 1)
    }

    @Test func queuedTapsAreAppliedOnceInOrder() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try DailyTapQueue.add(.init(kind: "prep", date: noon.addingTimeInterval(1)), in: directory)
        try DailyTapQueue.add(.init(kind: "water", date: noon), in: directory)
        var seen: [String] = []
        try DailyTapQueue.drain(directory) { seen.append($0.kind) }
        try DailyTapQueue.drain(directory) { seen.append($0.kind) }
        #expect(seen == ["water", "prep"])
    }

    @Test func theRingMovesBeforeTheAppAnswers() {
        let water = WidgetDaily(kind: "water", title: "Agua", iconName: "drop", progress: 1, step: 0.125)
        #expect(water.tapped(night: false).progress == 1)
        let pills = WidgetDaily(kind: "medicine", title: "Medicina", iconName: "pills", progress: 0, step: 0.5)
        #expect(pills.tapped(night: false).progress == 0.5)
        #expect(pills.tapped(night: false).startsAtBottom)
        #expect(pills.tapped(night: false).tapped(night: true).tapped(night: true).progress == 0)
    }
}
