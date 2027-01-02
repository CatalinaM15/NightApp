import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Personal maintenance areas and rough dates")
struct PersonalMaintenanceTests {
    private func container(_ schema: Schema, url: URL) throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
                           configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
    }

    @Test func migrationKeepsHistoryAndRoughDatesOnlyFillTheAnsweredTasks() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Migration.store")
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 12))!
        let dated = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
        do {
            let old = try container(Schema(versionedSchema: NightLoopSchemaV20.self), url: url)
            try MaintenanceStore.create(title: "Arreglar las cejas", kind: .personalMaintenance, frequency: .monthly,
                                        lastDate: dated, now: now, calendar: calendar, in: old.mainContext)
            for title in ["Pedicura", "Mine"] {
                try MaintenanceStore.create(title: title, kind: .personalMaintenance, frequency: .quarterly, in: old.mainContext)
            }
        }
        let new = try container(Schema(versionedSchema: NightLoopSchemaV21.self), url: url)
        let context = new.mainContext
        let items = try context.fetch(FetchDescriptor<MaintenanceItem>(sortBy: [SortDescriptor(\.title)]))
        #expect(items.map(\.title) == ["Arreglar las cejas", "Mine", "Pedicura"])
        let (brows, mine, pedicure) = (items[0], items[1], items[2])
        #expect(brows.records.map(\.date) == [dated])
        #expect(MaintenanceArea.of(brows, saved: []) == .hair)
        #expect(MaintenanceArea.of(mine, saved: []) == .other)
        try MaintenanceStore.setArea(.skin, for: mine, in: context)
        try MaintenanceStore.setArea(.body, for: mine, in: context)
        #expect(MaintenanceArea.of(mine, saved: try context.fetch(FetchDescriptor<MaintenanceItemArea>())) == .body)

        try MaintenanceStore.recordRough([(brows, .recently), (pedicure, .months1to3), (mine, .never)],
                                         now: now, calendar: calendar, in: context)
        #expect(brows.records.map(\.date) == [dated])
        #expect(mine.records.isEmpty)
        #expect(pedicure.records.map(\.date) == [calendar.date(from: DateComponents(year: 2026, month: 11, day: 3))!])
        #expect(brows.nextDueDate(calendar: calendar) == calendar.date(from: DateComponents(year: 2027, month: 1, day: 8)))
        #expect(brows.cycleElapsed(on: now, calendar: calendar) == 25.0 / 31)
        #expect([mine, pedicure, brows].sorted(by: MaintenanceItem.dueOrder).map(\.title) == ["Arreglar las cejas", "Pedicura", "Mine"])
    }
}
