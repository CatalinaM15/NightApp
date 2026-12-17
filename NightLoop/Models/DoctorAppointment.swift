import Foundation
import SwiftData

extension NightLoopSchemaV16 {
    @Model final class DoctorAppointment {
        @Attribute(.unique) var itemID: UUID
        var start: Date
        var end: Date
        var eventID: String
        var calendarID: String

        init(itemID: UUID, start: Date, end: Date, eventID: String, calendarID: String) {
            self.itemID = itemID
            self.start = start
            self.end = end
            self.eventID = eventID
            self.calendarID = calendarID
        }

        func daysUntilVisit(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Int {
            calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: start)).day ?? 0
        }

        func status(on date: Date) -> String {
            start < date ? "Visit awaiting confirmation" : "Scheduled visit"
        }
    }
}

typealias DoctorAppointment = NightLoopSchemaV16.DoctorAppointment
