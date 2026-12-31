import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Schema migrations")
struct SchemaMigrationTests {
    @Test func versionSixteenPreservesExperimentRecordsWhenAddingPeriods() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Experiments.store")
        let id = UUID()
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV16.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Experiments", schema: schema, url: url, cloudKitDatabase: .none))
            let routine = Routine(id: id, title: "Read", isGrouped: true, cardSlot: 5)
            container.mainContext.insert(routine)
            let step = NightRoutineStep(title: "Ten pages", order: 0, routine: routine)
            container.mainContext.insert(step)
            container.mainContext.insert(NightRoutineStepCompletion(date: .now, step: step))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV17.self)
        let migrated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Experiments", schema: schema, url: url, cloudKitDatabase: .none))
        let routine = try #require(try migrated.mainContext.fetch(FetchDescriptor<Routine>()).first)
        #expect(routine.id == id)
        #expect(routine.steps.first?.completions.count == 1)
        migrated.mainContext.insert(ExperimentPeriod(routineID: id, startDate: .now, durationDays: 21))
        try migrated.mainContext.save()
        #expect(try migrated.mainContext.fetch(FetchDescriptor<ExperimentPeriod>()).first?.durationDays == 21)
    }

    @Test func versionEighteenKeepsDailyHistoryWhenAddingHabitLinks() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Links.store")
        let stepID = UUID()
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV17.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Links", schema: schema, url: url, cloudKitDatabase: .none))
            let routine = Routine(title: "Daily", isGrouped: true, cardSlot: 4)
            container.mainContext.insert(routine)
            let step = NightRoutineStep(id: stepID, title: "Skin care", order: 0, routine: routine)
            container.mainContext.insert(step)
            container.mainContext.insert(NightRoutineStepCompletion(date: .now, step: step))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV18.self)
        let migrated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Links", schema: schema, url: url, cloudKitDatabase: .none))
        let step = try #require(try migrated.mainContext.fetch(FetchDescriptor<NightRoutineStep>()).first)
        #expect(step.id == stepID && step.completions.count == 1)
        migrated.mainContext.insert(HabitPlanLink(stepID: stepID, habitID: "habit-skin"))
        try migrated.mainContext.save()
        #expect(try migrated.mainContext.fetch(FetchDescriptor<HabitPlanLink>()).first?.habitID == "habit-skin")
    }

    @Test func versionNineteenKeepsHabitLinksAndStoresClosedDays() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Closed.store")
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV18.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Closed", schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(HabitPlanLink(stepID: UUID(), habitID: "habit-walk"))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV19.self)
        let migrated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Closed", schema: schema, url: url, cloudKitDatabase: .none))
        #expect(try migrated.mainContext.fetch(FetchDescriptor<HabitPlanLink>()).first?.habitID == "habit-walk")
        migrated.mainContext.insert(ClosedDay(dayKey: "2026-12-17", closedAt: .now))
        try migrated.mainContext.save()
        #expect(try migrated.mainContext.fetch(FetchDescriptor<ClosedDay>()).count == 1)
    }

    @Test func versionTwentyKeepsStepsAndAddsTheMinimumDay() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Base.store")
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV19.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Base", schema: schema, url: url, cloudKitDatabase: .none))
            container.mainContext.insert(ClosedDay(dayKey: "2026-12-17", closedAt: .now))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV20.self)
        let migrated = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Base", schema: schema, url: url, cloudKitDatabase: .none))
        #expect(try migrated.mainContext.fetch(FetchDescriptor<ClosedDay>()).count == 1)
        migrated.mainContext.insert(WaterDay(dayKey: "2026-12-17", glasses: 3))
        try migrated.mainContext.save()
        #expect(try migrated.mainContext.fetch(FetchDescriptor<WaterDay>()).first?.glasses == 3)
    }

    @Test func versionTenPreservesChoresAndSavesOrderAcrossReopening() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "ChoreOrder.store")
        let firstID = UUID(), secondID = UUID()
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV10.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Order", schema: schema, url: url, cloudKitDatabase: .none))
            let first = MaintenanceItem(id: firstID, title: "First", kind: .chores, frequency: .weekly, weekday: 0)
            container.mainContext.insert(first)
            container.mainContext.insert(MaintenanceItem(id: secondID, title: "Second", kind: .chores, frequency: .weekly, weekday: 0))
            container.mainContext.insert(MaintenanceRecord(date: Date(), item: first))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        do {
            let container = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
                configurations: ModelConfiguration("Order", schema: schema, url: url, cloudKitDatabase: .none))
            let context = container.mainContext
            let items = try context.fetch(FetchDescriptor<MaintenanceItem>())
            #expect(items.first { $0.id == firstID }?.records.count == 1)
            let current = MaintenanceStore.weeklyChores(for: 0, among: items, orders: [])
            #expect(try MaintenanceStore.moveWeeklyChore(current[1].id, to: current[0].id, in: context))
        }
        let reopened = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Order", schema: schema, url: url, cloudKitDatabase: .none))
        let orders = try reopened.mainContext.fetch(FetchDescriptor<WeeklyChoreOrder>())
        let items = try reopened.mainContext.fetch(FetchDescriptor<MaintenanceItem>())
        #expect(orders.count == 1)
        #expect(orders[0].itemIDs.count == 2)
        #expect(MaintenanceStore.weeklyChores(for: 0, among: items, orders: orders).map(\.id) == orders[0].itemIDs)
        #expect(items.first { $0.id == firstID }?.records.count == 1)
    }

    @Test func versionNineMigratesWithoutChangingHabitsOrCompletion() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Details.store")
        let stepID = UUID()
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV9.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration("Details", schema: schema, url: url, cloudKitDatabase: .none))
            let routine = Routine(title: "Daily", isGrouped: true, cardSlot: 4)
            container.mainContext.insert(routine)
            let step = NightRoutineStep(id: stepID, title: "Skincare", order: 0, routine: routine)
            container.mainContext.insert(step)
            container.mainContext.insert(NightRoutineStepCompletion(date: Date(), step: step))
            container.mainContext.insert(DailyStepSchedule(stepID: stepID, draft: DailyStepScheduleDraft()))
            try container.mainContext.save()
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV13.self)
        let container = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration("Details", schema: schema, url: url, cloudKitDatabase: .none))
        let context = container.mainContext
        let step = try #require(try context.fetch(FetchDescriptor<NightRoutineStep>()).first)
        #expect(step.id == stepID)
        #expect(step.completions.count == 1)
        #expect(try context.fetch(FetchDescriptor<DailyRoutineDetails>()).isEmpty)
        context.insert(DailyRoutineDetails(stepID: stepID, details: RoutineDetailDraft.parse("Cleanser\nSPF")))
        try context.save()
        #expect(try context.fetch(FetchDescriptor<DailyRoutineDetails>()).first?.titles == ["Cleanser", "SPF"])
    }

    @Test func versionOneRoutinesMigrateToAllDays() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "NightLoopMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "NightLoop.store")

        do {
            let oldSchema = Schema(versionedSchema: NightLoopSchemaV1.self)
            let oldConfiguration = ModelConfiguration("Migration", schema: oldSchema, url: storeURL, cloudKitDatabase: .none)
            let oldContainer = try ModelContainer(for: oldSchema, configurations: oldConfiguration)
            oldContainer.mainContext.insert(NightLoopSchemaV1.Routine(
                id: UUID(),
                title: "Existing ritual",
                iconName: "moon.stars",
                sortOrder: 0,
                isActive: true,
                activePeriodStartedDayKey: "2026-09-01"
            ))
            try oldContainer.mainContext.save()
        }

        let newSchema = Schema(versionedSchema: NightLoopSchemaV13.self)
        let newConfiguration = ModelConfiguration("Migration", schema: newSchema, url: storeURL, cloudKitDatabase: .none)
        let migratedContainer = try ModelContainer(
            for: newSchema,
            migrationPlan: NightLoopMigrationPlan.self,
            configurations: newConfiguration
        )
        let routines = try migratedContainer.mainContext.fetch(FetchDescriptor<Routine>())

        #expect(routines.count == 1)
        #expect(routines.first?.scheduledWeekdaysMask == RoutineSchedule.allDaysMask)
        #expect(routines.first?.isGrouped == false)
        #expect(routines.first?.steps.isEmpty == true)
        #expect(routines.first?.cardSlot == nil)
    }
}
