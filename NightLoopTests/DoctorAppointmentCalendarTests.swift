import EventKit
import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
struct DoctorAppointmentCalendarTests {
    private func container() throws -> ModelContainer {
        let schema = Schema(versionedSchema: NightLoopSchemaV16.self)
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private var start: Date {
        Calendar.autoupdatingCurrent.date(bySettingHour: 10, minute: 0, second: 0, of: .now)!
    }

    @Test func localVisitSavesAndEditsWithoutCalendarAccessOrHistory() throws {
        let container = try container()
        let context = container.mainContext
        let doctor = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .yearly, in: context)
        try DoctorAppointmentService.saveLocal(item: doctor, appointment: nil, start: start, end: start.addingTimeInterval(3600), in: context)
        let appointment = try #require(try context.fetch(FetchDescriptor<DoctorAppointment>()).first)
        #expect(appointment.eventID.isEmpty && appointment.calendarID.isEmpty)
        #expect(doctor.records.isEmpty)
        try DoctorAppointmentService.saveLocal(item: doctor, appointment: appointment, start: start.addingTimeInterval(3600), end: start.addingTimeInterval(7200), in: context)
        #expect(try context.fetchCount(FetchDescriptor<DoctorAppointment>()) == 1)
        #expect(appointment.start == start.addingTimeInterval(3600))
        #expect(MaintenanceItem.comingUp(from: [doctor], on: start, appointments: [appointment]).map(\.id) == [doctor.id])
    }

    @Test func switchingToLocalClearsOnlyCalendarLink() throws {
        let container = try container()
        let context = container.mainContext
        let doctor = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .yearly, in: context)
        let appointment = DoctorAppointment(itemID: doctor.id, start: start, end: start.addingTimeInterval(3600), eventID: "existing", calendarID: "personal")
        context.insert(appointment)
        try context.save()
        try DoctorAppointmentService.saveLocal(item: doctor, appointment: appointment, start: appointment.start, end: appointment.end, in: context)
        #expect(appointment.eventID.isEmpty && appointment.calendarID.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<DoctorAppointment>()) == 1)
        #expect(doctor.records.isEmpty)
    }

    @Test func removingHomeBaseVisitNeedsNoCalendarAccessEvenWhenLinked() throws {
        let container = try container()
        let context = container.mainContext
        let doctor = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .yearly, in: context)
        let appointment = DoctorAppointment(itemID: doctor.id, start: start, end: start.addingTimeInterval(3600), eventID: "existing", calendarID: "personal")
        context.insert(appointment)
        try context.save()
        try DoctorAppointmentService.cancel(appointment, eventStore: EKEventStore(), in: context)
        #expect(try context.fetchCount(FetchDescriptor<DoctorAppointment>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<MaintenanceItem>()) == 1)
    }

    @Test func localVisitRejectsWrongKindAndInvalidDatesWithoutSaving() throws {
        let container = try container()
        let context = container.mainContext
        let chore = try MaintenanceStore.create(title: "Oven", kind: .chores, frequency: .yearly, in: context)
        let doctor = try MaintenanceStore.create(title: "Dentist", kind: .doctorVisits, frequency: .yearly, in: context)
        #expect(throws: CalendarSyncError.self) {
            try DoctorAppointmentService.saveLocal(item: chore, appointment: nil, start: start, end: start.addingTimeInterval(3600), in: context)
        }
        for end in [start, start.addingTimeInterval(-3600), start.addingTimeInterval(86400)] {
            #expect(throws: CalendarSyncError.self) {
                try DoctorAppointmentService.saveLocal(item: doctor, appointment: nil, start: start, end: end, in: context)
            }
        }
        #expect(try context.fetchCount(FetchDescriptor<DoctorAppointment>()) == 0)
    }
}
