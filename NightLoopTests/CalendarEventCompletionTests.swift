import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Calendar event completion")
struct CalendarEventCompletionTests {
    @Test func completingAndReopeningAreIdempotentAndOccurrenceSpecific() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let completedAt = Date(timeIntervalSince1970: 1_000)
        let first = "calendar-work-recurring-event-1000"
        let next = "calendar-work-recurring-event-2000"
        try CalendarEventCompletionStore.setCompleted(true, eventID: first, at: completedAt, in: context)
        try CalendarEventCompletionStore.setCompleted(true, eventID: first, at: completedAt.addingTimeInterval(60), in: context)
        var records = try context.fetch(FetchDescriptor<CalendarEventCompletion>())
        #expect(records.count == 1)
        #expect(records.first?.completedAt == completedAt)
        #expect(!records.contains { $0.eventID == next })
        try CalendarEventCompletionStore.setCompleted(true, eventID: next, in: context)
        try CalendarEventCompletionStore.setCompleted(false, eventID: first, in: context)
        try CalendarEventCompletionStore.setCompleted(false, eventID: first, in: context)
        records = try context.fetch(FetchDescriptor<CalendarEventCompletion>())
        #expect(records.map(\.eventID) == [next])
    }

    @Test func completionIsSharedAcrossContextsAndFilteredToVisibleEvents() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        try CalendarEventCompletionStore.setCompleted(true, eventID: "overnight", in: container.mainContext)
        try CalendarEventCompletionStore.setCompleted(true, eventID: "other-day", in: container.mainContext)
        let visibleIDs = ["overnight", "not-completed"]
        let freshContext = ModelContext(container)
        let records = try freshContext.fetch(FetchDescriptor<CalendarEventCompletion>(predicate: #Predicate { visibleIDs.contains($0.eventID) }))
        #expect(records.map(\.eventID) == ["overnight"])
    }

    @Test func schedulingPreservesCompletionWithoutCompletingOtherOccurrences() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let done = Date(timeIntervalSince1970: 1000)
        try CalendarEventCompletionStore.setCompleted(true, eventID: "all-day", at: done, in: context)
        try CalendarEventCompletionStore.moveCompletion(from: "all-day", to: "timed", in: context)
        var records = try context.fetch(FetchDescriptor<CalendarEventCompletion>())
        #expect(records.count == 1)
        #expect(records.first?.eventID == "timed")
        #expect(records.first?.completedAt == done)
        try CalendarEventCompletionStore.moveCompletion(from: "other-occurrence", to: "other-timed", in: context)
        try CalendarEventCompletionStore.setCompleted(true, eventID: "all-day", in: context)
        try CalendarEventCompletionStore.moveCompletion(from: "all-day", to: "timed", in: context)
        records = try context.fetch(FetchDescriptor<CalendarEventCompletion>())
        #expect(records.count == 1)
        #expect(records.first?.eventID == "timed")
    }

    @Test func blankIdentityIsRejectedWithoutWriting() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        #expect(throws: (any Error).self) {
            try CalendarEventCompletionStore.setCompleted(true, eventID: " \n", in: container.mainContext)
        }
        #expect(try container.mainContext.fetchCount(FetchDescriptor<CalendarEventCompletion>()) == 0)
    }

    @Test func migrationPreservesPlansAndCompletionSurvivesReopeningStore() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("migration.store")
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV14.self)
            let old = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            old.mainContext.insert(AllDayTask(title: "Keep all day", date: .now))
            old.mainContext.insert(ScheduledTask(title: "Keep timed", iconName: "book", startDate: .now, durationMinutes: 30))
            try old.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV15.self)
        let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        do {
            let migrated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self, configurations: configuration)
            #expect(try migrated.mainContext.fetch(FetchDescriptor<AllDayTask>()).first?.title == "Keep all day")
            #expect(try migrated.mainContext.fetch(FetchDescriptor<ScheduledTask>()).first?.title == "Keep timed")
            try CalendarEventCompletionStore.setCompleted(true, eventID: "calendar-event", in: migrated.mainContext)
        }
        let reopened = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self, configurations: configuration)
        #expect(try reopened.mainContext.fetch(FetchDescriptor<CalendarEventCompletion>()).first?.eventID == "calendar-event")
    }
}
