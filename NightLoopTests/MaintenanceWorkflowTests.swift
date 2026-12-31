import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Chores and doctor visits")
struct MaintenanceWorkflowTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Bogota")!
        calendar.firstWeekday = 2
        return calendar
    }

    private func day(_ day: Int) -> Date { date(2026, 11, day) }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func makeContainer() throws -> ModelContainer {
        let schema = Schema(versionedSchema: NightLoopSchemaV11.self)
        return try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
                                  configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    @Test func scheduledVisitsUseAppointmentWindowAndRequireConfirmation() throws {
        let schema = Schema(versionedSchema: NightLoopSchemaV16.self)
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let doctor = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .semiannual, in: context)
        let appointment = DoctorAppointment(itemID: doctor.id, start: day(30), end: day(30).addingTimeInterval(3600), eventID: "test", calendarID: "test")
        context.insert(appointment)
        try context.save()
        #expect(doctor.records.isEmpty)
        #expect(MaintenanceItem.comingUp(from: [doctor], on: day(24), appointments: [appointment], calendar: calendar).isEmpty)
        #expect(MaintenanceItem.comingUp(from: [doctor], on: day(25), appointments: [appointment], calendar: calendar).map(\.id) == [doctor.id])
        #expect(appointment.status(on: day(30).addingTimeInterval(60)) == "Visit awaiting confirmation")
        try MaintenanceStore.recordVisit(doctor, on: day(20), confirming: appointment, now: day(30), calendar: calendar, in: context)
        #expect(try context.fetch(FetchDescriptor<DoctorAppointment>()).count == 1)
        try MaintenanceStore.recordVisit(doctor, on: day(30), confirming: appointment, now: day(30), calendar: calendar, in: context)
        #expect(try context.fetch(FetchDescriptor<DoctorAppointment>()).isEmpty)
        #expect(doctor.daysUntilDue(on: day(30), calendar: calendar) != nil)
    }

    @Test func versionFifteenMigratesToScheduledVisitsWithoutLosingHistory() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Migration.store")
        let id: UUID
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV15.self)
            let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
            let item = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .yearly,
                lastDate: day(20), now: day(25), calendar: calendar, in: container.mainContext)
            id = item.id
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV16.self)
        let container = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        let context = container.mainContext
        let item = try #require(try context.fetch(FetchDescriptor<MaintenanceItem>()).first)
        #expect(item.id == id)
        #expect(item.records.count == 1)
        context.insert(DoctorAppointment(itemID: id, start: day(30), end: day(30).addingTimeInterval(3600), eventID: "test", calendarID: "test"))
        try context.save()
        #expect(try ModelContext(container).fetch(FetchDescriptor<DoctorAppointment>()).count == 1)
    }

    @Test func comingUpExcludesWeeklyUndatedAndLaterItemsAndSortsByDueDate() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let today = day(25)
        let overdue = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .monthly,
            lastDate: date(2026, 10, 20), now: today, calendar: calendar, in: context)
        let dueToday = try MaintenanceStore.create(title: "Oven", kind: .personalMaintenance, frequency: .monthly,
            lastDate: date(2026, 10, 25), now: today, calendar: calendar, in: context)
        let soon = try MaintenanceStore.create(title: "Haircut", kind: .personalMaintenance, frequency: .quarterly,
            lastDate: date(2026, 8, 30), now: today, calendar: calendar, in: context)
        let later = try MaintenanceStore.create(title: "Later", kind: .personalMaintenance, frequency: .monthly,
            lastDate: day(1), now: today, calendar: calendar, in: context)
        let weekly = try MaintenanceStore.create(title: "Weekly", kind: .chores, frequency: .weekly, weekday: 0,
            lastDate: day(1), now: today, calendar: calendar, in: context)
        let undated = try MaintenanceStore.create(title: "No history", kind: .personalMaintenance, frequency: .yearly, in: context)
        let archived = try MaintenanceStore.create(title: "Archived chore", kind: .chores, frequency: .monthly,
            lastDate: date(2026, 10, 25), now: today, calendar: calendar, in: context)
        #expect(MaintenanceItem.comingUp(from: [archived], on: today, calendar: calendar).isEmpty)
        #expect(MaintenanceItem.comingUp(from: [soon, undated, weekly, later, dueToday, overdue], on: today, calendar: calendar).map(\.id)
            == [overdue.id, dueToday.id, soon.id])
        #expect(MaintenanceItem.comingUp(from: [weekly, undated, later], on: today, calendar: calendar).isEmpty)
    }

    @Test(arguments: MaintenanceKind.allCases)
    func dueIndicatorsRequireHistoryAndFollowLatestRecord(kind: MaintenanceKind) throws {
        let container = try makeContainer()
        let context = container.mainContext
        let item = try MaintenanceStore.create(title: "Care", kind: kind, frequency: .monthly, in: context)
        #expect(item.daysUntilDue(on: day(25), calendar: calendar) == nil)
        try MaintenanceStore.record(item, on: date(2026, 10, 25), now: day(25), calendar: calendar, in: context)
        #expect(item.daysUntilDue(on: day(19), calendar: calendar) == 6)
        #expect(item.daysUntilDue(on: day(20), calendar: calendar) == 5)
        #expect(item.daysUntilDue(on: day(25), calendar: calendar) == 0)
        #expect(item.daysUntilDue(on: day(26), calendar: calendar) == -1)
        try MaintenanceStore.record(item, on: day(25), now: day(25), calendar: calendar, in: context)
        try MaintenanceStore.record(item, on: day(1), now: day(25), calendar: calendar, in: context)
        #expect(item.daysUntilDue(on: day(25), calendar: calendar) == 30)
    }

    @Test(arguments: MaintenanceFrequency.allCases)
    func dueDatesUseCalendarIntervals(frequency: MaintenanceFrequency) throws {
        let container = try makeContainer()
        let context = container.mainContext
        let item = try MaintenanceStore.create(title: "Care", kind: .chores, frequency: frequency,
            weekday: frequency == .weekly ? 0 : nil, lastDate: date(2026, 1, 31),
            now: day(25), calendar: calendar, in: context)
        let due: Date
        switch frequency {
        case .weekly: due = date(2026, 2, 7)
        case .monthly: due = date(2026, 2, 28)
        case .quarterly: due = date(2026, 4, 30)
        case .semiannual: due = date(2026, 7, 31)
        case .yearly: due = date(2027, 1, 31)
        }
        #expect(item.daysUntilDue(on: due, calendar: calendar) == 0)
        #expect(item.daysUntilDue(on: due.addingTimeInterval(86_400), calendar: calendar) == -1)
    }

    @Test func personalMaintenanceSupportsOnlyMonthlyAndLongerFrequencies() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let entries = try MaintenanceBatchParser.parse("Monthly:\nHaircut\nQuarterly:\nReview wardrobe\nEvery 6 Months:\nReplace supplies\nYearly:\nPersonal review", kind: .personalMaintenance, defaultFrequency: .monthly, defaultWeekday: nil)
        let personal = try MaintenanceStore.createBatch(entries: entries, kind: .personalMaintenance, in: context)
        #expect(personal.count == 4)
        #expect(MaintenanceKind.personalMaintenance.frequencies == [.monthly, .quarterly, .semiannual, .yearly])
        #expect(!MaintenanceBatchParser.template(for: .personalMaintenance).contains("Monday:"))
        #expect(throws: MaintenanceStoreError.invalidSchedule) {
            try MaintenanceStore.create(title: "Weekly", kind: .personalMaintenance, frequency: .weekly, weekday: 0, in: context)
        }
        #expect(throws: MaintenanceBatchError.self) {
            try MaintenanceBatchParser.parse("Monday:\nWeekly task", kind: .personalMaintenance, defaultFrequency: .monthly, defaultWeekday: 0)
        }
        #expect(throws: MaintenanceBatchError.self) {
            try MaintenanceBatchParser.parse("Weekly:\nWeekly task", kind: .personalMaintenance, defaultFrequency: .monthly, defaultWeekday: 0)
        }
        let legacy = MaintenanceItem(title: "Existing task", kind: .personalMaintenance, frequency: .weekly, weekday: 0)
        context.insert(legacy)
        let record = MaintenanceRecord(date: day(23), item: legacy)
        context.insert(record)
        try context.save()
        #expect(MaintenanceStore.chores(on: day(23), kind: .personalMaintenance, among: [legacy], calendar: calendar).isEmpty)
        try MaintenanceStore.update(legacy, title: "Existing task", frequency: .monthly, in: context)
        #expect(legacy.weekday == nil)
        #expect(legacy.records.first?.id == record.id)
        let fresh = ModelContext(container)
        #expect(try fresh.fetch(FetchDescriptor<MaintenanceItem>()).filter { $0.kind == "personalMaintenance" }.count == 5)
    }

    @Test func weeklyChoresKeepCustomOrderAcrossEditsAndRejectCrossDayMoves() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let items = try MaintenanceStore.createBatch(titles: ["Zebra", "Apple", "Middle"], kind: .chores,
            frequency: .weekly, weekday: 0, in: context)
        let tuesday = try MaintenanceStore.create(title: "Tuesday", kind: .chores, frequency: .weekly, weekday: 1, in: context)
        let record = try MaintenanceStore.record(items[0], on: day(23), now: day(25), calendar: calendar, in: context)
        func ordered() throws -> [UUID] {
            MaintenanceStore.chores(on: day(23), among: try context.fetch(FetchDescriptor<MaintenanceItem>()),
                orders: try context.fetch(FetchDescriptor<WeeklyChoreOrder>()), calendar: calendar).map(\.id)
        }
        #expect(try ordered() == items.map(\.id))
        #expect(try MaintenanceStore.moveWeeklyChore(items[2].id, to: items[0].id, in: context))
        #expect(try ordered() == [items[2].id, items[0].id, items[1].id])
        try MaintenanceStore.update(items[0], title: "Corrected typo", frequency: .weekly, weekday: 0, in: context)
        #expect(try ordered() == [items[2].id, items[0].id, items[1].id])
        #expect(items[0].records.first?.id == record.id)
        #expect(!(try MaintenanceStore.moveWeeklyChore(tuesday.id, to: items[0].id, in: context)))
        #expect(!(try MaintenanceStore.moveWeeklyChore(UUID(), to: items[0].id, in: context)))
        #expect(try MaintenanceStore.moveWeeklyChore(items[2].id, to: items[1].id, in: context))
        #expect(try ordered() == [items[0].id, items[1].id, items[2].id])
        let appended = try MaintenanceStore.create(title: "AAA new", kind: .chores, frequency: .weekly, weekday: 0, in: context)
        #expect(try ordered().last == appended.id)
        try MaintenanceStore.delete(items[1], in: context)
        #expect(try ordered() == [items[0].id, items[2].id, appended.id])
    }

    @Test func fixedSchedulesAndValidationRejectBadInputBeforeInserting() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = day(25)
        #expect(throws: MaintenanceStoreError.emptyTitle) {
            try MaintenanceStore.create(title: " \n ", kind: .chores, frequency: .monthly, in: context)
        }
        #expect(throws: MaintenanceStoreError.invalidSchedule) {
            try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .weekly, weekday: 0, in: context)
        }
        #expect(throws: MaintenanceStoreError.invalidSchedule) {
            try MaintenanceStore.create(title: "Laundry", kind: .chores, frequency: .weekly, weekday: 7, in: context)
        }
        #expect(throws: MaintenanceStoreError.invalidSchedule) {
            try MaintenanceStore.create(title: "Laundry", kind: .chores, frequency: .weekly, in: context)
        }
        #expect(throws: MaintenanceStoreError.futureDate) {
            try MaintenanceStore.create(title: "Laundry", kind: .chores, frequency: .monthly, lastDate: day(26), now: now, calendar: calendar, in: context)
        }
        #expect(try context.fetch(FetchDescriptor<MaintenanceItem>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<MaintenanceRecord>()).isEmpty)
        #expect(MaintenanceKind.chores.frequencies.count == 5)
        #expect(MaintenanceKind.doctorVisits.frequencies == [.monthly, .quarterly, .semiannual, .yearly])
        let item = try MaintenanceStore.create(title: " Laundry ", kind: .chores, frequency: .weekly, weekday: 0, in: context)
        #expect(item.title == "Laundry")
        #expect(item.weekday == RoutineWeekday.monday.rawValue)
    }

    @Test func editingPreservesIdentityAndHistoryAndClearsWeeklyDayWhenFrequencyChanges() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let item = try MaintenanceStore.create(title: "Kitchen", kind: .chores, frequency: .weekly, weekday: 3,
                                               lastDate: day(20), now: day(25), calendar: calendar, in: context)
        let itemID = item.id
        let recordID = try #require(item.records.first?.id)
        try MaintenanceStore.update(item, title: " Deep clean kitchen ", frequency: .quarterly, weekday: 3, in: context)
        #expect(item.title == "Deep clean kitchen")
        #expect(item.frequency == MaintenanceFrequency.quarterly.rawValue)
        #expect(item.weekday == nil)
        #expect(item.id == itemID)
        #expect(item.records.first?.id == recordID)
        #expect(throws: MaintenanceStoreError.emptyTitle) {
            try MaintenanceStore.update(item, title: "  ", frequency: .yearly, in: context)
        }
        #expect(item.title == "Deep clean kitchen")
        #expect(item.frequency == MaintenanceFrequency.quarterly.rawValue)
    }

    @Test func backdatingDoesNotReplaceTheLatestRecordAndDuplicateDaysAreRejected() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = day(25)
        let item = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .semiannual, in: context)
        #expect(item.elapsedText(on: now, calendar: calendar) == "No date recorded")
        let recent = try MaintenanceStore.record(item, on: date(2026, 10, 25), now: now, calendar: calendar, in: context)
        try MaintenanceStore.record(item, on: date(2026, 4, 25), now: now, calendar: calendar, in: context)
        #expect(item.records.count == 2)
        #expect(item.lastRecordedDate == recent.date)
        #expect(item.elapsedText(on: now, calendar: calendar) == "1 month ago")
        #expect(throws: MaintenanceStoreError.duplicateDate) {
            try MaintenanceStore.record(item, on: date(2026, 10, 25).addingTimeInterval(3600), now: now, calendar: calendar, in: context)
        }
        #expect(throws: MaintenanceStoreError.futureDate) {
            try MaintenanceStore.record(item, on: day(26), now: now, calendar: calendar, in: context)
        }
        #expect(item.records.count == 2)
    }

    @Test func historyDatesCanBeCorrectedWithoutDuplicatingOrLosingOtherDates() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = day(25)
        let item = try MaintenanceStore.create(title: "Clean oven", kind: .chores, frequency: .monthly, in: context)
        let first = try MaintenanceStore.record(item, on: day(20), now: now, calendar: calendar, in: context)
        let second = try MaintenanceStore.record(item, on: day(24), now: now, calendar: calendar, in: context)
        let secondID = second.id
        try MaintenanceStore.updateDate(second, to: day(22), now: now, calendar: calendar, in: context)
        #expect(second.id == secondID)
        #expect(item.elapsedText(on: now, calendar: calendar) == "3 days ago")
        #expect(throws: MaintenanceStoreError.duplicateDate) {
            try MaintenanceStore.updateDate(second, to: first.date, now: now, calendar: calendar, in: context)
        }
        #expect(calendar.isDate(second.date, inSameDayAs: day(22)))
        #expect(throws: MaintenanceStoreError.futureDate) {
            try MaintenanceStore.updateDate(second, to: day(26), now: now, calendar: calendar, in: context)
        }
        #expect(item.records.count == 2)
    }

    @Test func undoRemovesOnlyItsRecordAndDeletingAnEntryCascadesItsHistory() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let now = day(25)
        let item = try MaintenanceStore.create(title: "Dermatologist", kind: .doctorVisits, frequency: .yearly, in: context)
        try MaintenanceStore.record(item, on: day(20), now: now, calendar: calendar, in: context)
        let latest = try MaintenanceStore.record(item, on: now, now: now, calendar: calendar, in: context)
        try MaintenanceStore.removeRecord(id: latest.id, in: context)
        #expect(item.records.count == 1)
        #expect(calendar.isDate(try #require(item.lastRecordedDate), inSameDayAs: day(20)))
        try MaintenanceStore.removeRecord(id: UUID(), in: context)
        #expect(item.records.count == 1)
        try MaintenanceStore.delete(item, in: context)
        #expect(try context.fetch(FetchDescriptor<MaintenanceItem>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<MaintenanceRecord>()).isEmpty)
    }

    @Test func weeklyChecksResetAtTheCalendarWeekBoundaryAndLongerPeriodsUseElapsedTime() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let item = try MaintenanceStore.create(title: "Bedding", kind: .chores, frequency: .weekly, weekday: 6, in: context)
        try MaintenanceStore.record(item, on: day(22), now: day(25), calendar: calendar, in: context)
        #expect(item.isRecordedThisWeek(on: day(22), calendar: calendar))
        #expect(!item.isRecordedThisWeek(on: day(23), calendar: calendar))
        #expect(!item.isRecorded(on: day(25), calendar: calendar))
        try MaintenanceStore.record(item, on: day(25), now: day(25), calendar: calendar, in: context)
        #expect(item.isRecordedThisWeek(on: day(25), calendar: calendar))
        #expect(item.elapsedText(on: day(25), calendar: calendar) == "Today")
    }

    @Test func batchInputHandlesBlankLinesAndWindowsLineEndings() {
        #expect(MaintenanceStore.batchTitles(from: " Laundry \r\n\r\nClean oven\n  Bedding  \r") == ["Laundry", "Clean oven", "Bedding"])
        #expect(MaintenanceStore.batchTitles(from: " \n\t\r\n ").isEmpty)
    }

    @Test func batchCreatesIndependentEntriesWithSharedScheduleAndOptionalHistory() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let chores = try MaintenanceStore.createBatch(titles: [" Laundry ", "Bedding"], kind: .chores,
                                                      frequency: .weekly, weekday: 0, in: context)
        #expect(chores.map(\.title) == ["Laundry", "Bedding"])
        #expect(Set(chores.map(\.id)).count == 2)
        #expect(chores.allSatisfy { $0.weekday == 0 && $0.frequency == "weekly" && $0.records.isEmpty })
        let doctors = try MaintenanceStore.createBatch(titles: ["Dentist", "Dermatologist"], kind: .doctorVisits,
                                                       frequency: .semiannual, lastDate: day(20), now: day(25), calendar: calendar, in: context)
        #expect(doctors.allSatisfy { $0.kind == "doctorVisits" && $0.frequency == "semiannual" && $0.weekday == nil && $0.records.count == 1 })
        #expect(Set(doctors.flatMap(\.records).map(\.id)).count == 2)
        try MaintenanceStore.update(chores[0], title: "Laundry and towels", frequency: .monthly, in: context)
        #expect(chores[1].title == "Bedding")
        #expect(chores[1].frequency == "weekly")
        let freshContext = ModelContext(container)
        #expect(try freshContext.fetch(FetchDescriptor<MaintenanceItem>()).count == 4)
        #expect(try freshContext.fetch(FetchDescriptor<MaintenanceRecord>()).count == 2)
    }

    @Test func invalidBatchesSaveNothingAndPreserveExistingEntries() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let existing = try MaintenanceStore.create(title: "Keep this", kind: .chores, frequency: .yearly, in: context)
        #expect(throws: MaintenanceStoreError.emptyTitle) {
            try MaintenanceStore.createBatch(titles: [], kind: .chores, frequency: .monthly, in: context)
        }
        #expect(throws: MaintenanceStoreError.emptyTitle) {
            try MaintenanceStore.createBatch(titles: ["Valid", " ", "Another"], kind: .chores, frequency: .monthly, in: context)
        }
        #expect(throws: MaintenanceStoreError.invalidSchedule) {
            try MaintenanceStore.createBatch(titles: ["Dentist", "Vision"], kind: .doctorVisits, frequency: .weekly, weekday: 0, in: context)
        }
        #expect(throws: MaintenanceStoreError.futureDate) {
            try MaintenanceStore.createBatch(titles: ["Oven", "Bathroom"], kind: .chores, frequency: .monthly,
                                             lastDate: day(26), now: day(25), calendar: calendar, in: context)
        }
        #expect(try context.fetch(FetchDescriptor<MaintenanceItem>()).map(\.id) == [existing.id])
        #expect(try context.fetch(FetchDescriptor<MaintenanceRecord>()).isEmpty)
    }

    @Test func versionSixMigratesWithoutChangingExistingDataAndNewHistoryPersists() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Migration.store")
        let stepID = UUID()
        let projectID = UUID()
        let recordDate = day(20)
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV6.self)
            let configuration = ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: configuration)
            let context = container.mainContext
            let routine = Routine(title: "Daily Care", isGrouped: true, cardSlot: 4)
            context.insert(routine)
            let step = NightRoutineStep(id: stepID, title: "Skincare", order: 0, routine: routine)
            context.insert(step)
            context.insert(DailyCareStepGroup(stepID: stepID, period: .morning))
            context.insert(NightRoutineStepCompletion(date: recordDate, step: step, calendar: calendar))
            context.insert(NightProject(id: projectID, name: "Keep project"))
            context.insert(DailyNote(date: recordDate, text: "Keep note", calendar: calendar))
            context.insert(CardOption(category: .bodyCare, name: "Hair Wash", scheduledWeekdaysMask: RoutineWeekday.tuesday.bit, sortOrder: 0))
            try context.save()
        }
        var itemID: UUID!
        do {
            let schema = Schema(versionedSchema: NightLoopSchemaV11.self)
            let configuration = ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self, configurations: configuration)
            let context = container.mainContext
            #expect(try context.fetch(FetchDescriptor<NightRoutineStep>()).first?.id == stepID)
            #expect(try context.fetch(FetchDescriptor<NightRoutineStepCompletion>()).count == 1)
            #expect(try context.fetch(FetchDescriptor<DailyCareStepGroup>()).first?.period == "morning")
            #expect(try context.fetch(FetchDescriptor<NightProject>()).first?.id == projectID)
            #expect(try context.fetch(FetchDescriptor<DailyNote>()).first?.text == "Keep note")
            #expect(try context.fetch(FetchDescriptor<CardOption>()).first?.scheduledWeekdaysMask == RoutineWeekday.tuesday.bit)
            #expect(try context.fetch(FetchDescriptor<MaintenanceItem>()).isEmpty)
            let item = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .semiannual,
                                                   lastDate: recordDate, now: day(25), calendar: calendar, in: context)
            itemID = item.id
        }
        let schema = Schema(versionedSchema: NightLoopSchemaV11.self)
        let configuration = ModelConfiguration("Migration", schema: schema, url: url, cloudKitDatabase: .none)
        let reopened = try ModelContainer(for: schema, migrationPlan: NightLoopMigrationPlan.self, configurations: configuration)
        let item = try #require(try reopened.mainContext.fetch(FetchDescriptor<MaintenanceItem>()).first)
        #expect(item.id == itemID)
        #expect(item.kind == MaintenanceKind.doctorVisits.rawValue)
        #expect(item.frequency == MaintenanceFrequency.semiannual.rawValue)
        #expect(item.records.count == 1)
        #expect(calendar.isDate(try #require(item.lastRecordedDate), inSameDayAs: recordDate))
    }
}
