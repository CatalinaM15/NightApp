import Foundation
import SwiftData

enum MaintenanceKind: String, CaseIterable, Identifiable {
    case chores, personalMaintenance, doctorVisits

    /// Chores live in Family Base now: hidden here, their data stays.
    static let visible: [Self] = [.personalMaintenance, .doctorVisits]
    static func visible(_ rawValue: String) -> Self? { visible.first { $0.rawValue == rawValue } }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .chores: "House Chores"
        case .personalMaintenance: "Personal Maintenance"
        case .doctorVisits: "Doctor Visits"
        }
    }
    var iconName: String {
        switch self {
        case .chores: "house"
        case .personalMaintenance: "person.crop.circle"
        case .doctorVisits: "stethoscope"
        }
    }
    var itemName: String {
        switch self {
        case .chores: "Chore"
        case .personalMaintenance: "Personal Task"
        case .doctorVisits: "Doctor"
        }
    }
    var pluralName: String {
        switch self {
        case .chores: "Chores"
        case .personalMaintenance: "Personal Tasks"
        case .doctorVisits: "Doctors"
        }
    }
    var recordAction: String { self == .doctorVisits ? "Record Visit" : "Record Completion" }
    var frequencies: [MaintenanceFrequency] {
        MaintenanceFrequency.allCases.filter { self == .chores || $0 != .weekly }
    }
}

enum MaintenanceFrequency: String, CaseIterable, Identifiable {
    case weekly, monthly, quarterly, semiannual, yearly

    var id: String { rawValue }
    var title: String {
        switch self {
        case .weekly: "Weekly"
        case .monthly: "Monthly"
        case .quarterly: "Every 3 Months"
        case .semiannual: "Every 6 Months"
        case .yearly: "Yearly"
        }
    }
}

extension NightLoopSchemaV7 {
    @Model final class MaintenanceItem {
        @Attribute(.unique) var id: UUID
        var title: String
        var kind: String
        var frequency: String
        var weekday: Int?
        @Relationship(deleteRule: .cascade, inverse: \MaintenanceRecord.item)
        var records: [MaintenanceRecord]

        init(id: UUID = UUID(), title: String, kind: MaintenanceKind, frequency: MaintenanceFrequency, weekday: Int? = nil) {
            self.id = id
            self.title = title
            self.kind = kind.rawValue
            self.frequency = frequency.rawValue
            self.weekday = weekday
            self.records = []
        }
    }

    @Model final class MaintenanceRecord {
        @Attribute(.unique) var id: UUID
        var date: Date
        var item: MaintenanceItem?

        init(id: UUID = UUID(), date: Date, item: MaintenanceItem) {
            self.id = id
            self.date = date
            self.item = item
        }
    }
}

typealias MaintenanceItem = NightLoopSchemaV7.MaintenanceItem
typealias MaintenanceRecord = NightLoopSchemaV7.MaintenanceRecord

extension MaintenanceItem {
    static func comingUp(from items: [MaintenanceItem], on date: Date, appointments: [DoctorAppointment] = [], calendar: Calendar = .autoupdatingCurrent) -> [MaintenanceItem] {
        items.compactMap { item -> (item: MaintenanceItem, days: Int)? in
            guard MaintenanceKind.visible(item.kind) != nil,
                  MaintenanceFrequency(rawValue: item.frequency) != .weekly,
                  let days = item.comingUpDays(on: date, appointments: appointments, calendar: calendar), days <= 5 else { return nil }
            return (item, days)
        }
        .sorted {
            if $0.days != $1.days { return $0.days < $1.days }
            return $0.item.title.localizedStandardCompare($1.item.title) == .orderedAscending
        }
        .map(\.item)
    }

    func comingUpDays(on date: Date, appointments: [DoctorAppointment], calendar: Calendar = .autoupdatingCurrent) -> Int? {
        if kind == MaintenanceKind.doctorVisits.rawValue,
           let appointment = appointments.first(where: { $0.itemID == id }) {
            return appointment.daysUntilVisit(on: date, calendar: calendar)
        }
        return daysUntilDue(on: date, calendar: calendar)
    }

    var lastRecordedDate: Date? { records.map(\.date).max() }

    func daysUntilDue(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Int? {
        guard let last = lastRecordedDate, let frequency = MaintenanceFrequency(rawValue: frequency) else { return nil }
        let interval: (Calendar.Component, Int)
        switch frequency {
        case .weekly: interval = (.day, 7)
        case .monthly: interval = (.month, 1)
        case .quarterly: interval = (.month, 3)
        case .semiannual: interval = (.month, 6)
        case .yearly: interval = (.year, 1)
        }
        guard let due = calendar.date(byAdding: interval.0, value: interval.1, to: calendar.startOfDay(for: last)) else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: due).day
    }

    func elapsedText(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> String {
        guard let last = lastRecordedDate else { return "No date recorded" }
        let components = calendar.dateComponents([.year, .month, .day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: date))
        let years = components.year ?? 0
        let months = components.month ?? 0
        let days = components.day ?? 0
        if years > 0 { return "\(years) year\(years == 1 ? "" : "s") ago" }
        if months > 0 { return "\(months) month\(months == 1 ? "" : "s") ago" }
        if days >= 7 { return "\(days / 7) week\(days / 7 == 1 ? "" : "s") ago" }
        if days > 0 { return "\(days) day\(days == 1 ? "" : "s") ago" }
        return "Today"
    }

    func isRecorded(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        records.contains { calendar.isDate($0.date, inSameDayAs: date) }
    }

    func isRecordedThisWeek(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard let range = calendar.weekRange(containing: date) else { return false }
        return records.contains { range.contains($0.date) }
    }
}

extension NightLoopSchemaV11 {
    @Model final class WeeklyChoreOrder {
        @Attribute(.unique) var weekday: Int
        var itemIDs: [UUID]

        init(weekday: Int, itemIDs: [UUID]) {
            self.weekday = weekday
            self.itemIDs = itemIDs
        }
    }
}

typealias WeeklyChoreOrder = NightLoopSchemaV11.WeeklyChoreOrder
