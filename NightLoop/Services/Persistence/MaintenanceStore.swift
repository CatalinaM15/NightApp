import Foundation
import SwiftData

enum MaintenanceStoreError: LocalizedError, Equatable {
    case emptyTitle, invalidSchedule, futureDate, duplicateDate

    var errorDescription: String? {
        switch self {
        case .emptyTitle: "Enter a name before saving."
        case .invalidSchedule: "Choose a supported frequency and a weekday for weekly chores."
        case .futureDate: "Choose today or an earlier date."
        case .duplicateDate: "This date is already in the history."
        }
    }
}

struct MaintenanceWeekChange {
    var addedIDs: [UUID] = []
    var removed: [(id: UUID, date: Date)] = []
}

@MainActor
enum MaintenanceStore {
    @discardableResult
    static func create(
        title: String, kind: MaintenanceKind, frequency: MaintenanceFrequency,
        weekday: Int? = nil, lastDate: Date? = nil, now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws -> MaintenanceItem {
        try createBatch(titles: [title], kind: kind, frequency: frequency, weekday: weekday,
                        lastDate: lastDate, now: now, calendar: calendar, in: context)[0]
    }

    static func batchTitles(from text: String) -> [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    @discardableResult
    static func createBatch(
        titles: [String], kind: MaintenanceKind, frequency: MaintenanceFrequency,
        weekday: Int? = nil, lastDate: Date? = nil, now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws -> [MaintenanceItem] {
        try createBatch(entries: titles.map { MaintenanceBatchEntry(title: $0, frequency: frequency, weekday: weekday) },
                        kind: kind, lastDate: lastDate, now: now, calendar: calendar, in: context)
    }

    @discardableResult
    static func createBatch(
        entries: [MaintenanceBatchEntry], kind: MaintenanceKind,
        lastDate: Date? = nil, now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws -> [MaintenanceItem] {
        guard !entries.isEmpty else { throw MaintenanceStoreError.emptyTitle }
        let normalized = try entries.map { entry in
            MaintenanceBatchEntry(title: try validatedTitle(entry.title), frequency: entry.frequency,
                                  weekday: try validatedWeekday(entry.weekday, kind: kind, frequency: entry.frequency))
        }
        let date = try lastDate.map { try validatedDate($0, now: now, calendar: calendar) }
        let items = normalized.map { MaintenanceItem(title: $0.title, kind: kind, frequency: $0.frequency, weekday: $0.weekday) }
        let existingItems = try context.fetch(FetchDescriptor<MaintenanceItem>())
        let orders = try context.fetch(FetchDescriptor<WeeklyChoreOrder>())
        try context.transaction {
            for day in Set(items.filter { $0.frequency == MaintenanceFrequency.weekly.rawValue }.compactMap(\.weekday)) {
                let existingIDs = existingItems.filter { $0.weekday == day && $0.frequency == MaintenanceFrequency.weekly.rawValue }
                    .map(\.id).sorted { $0.uuidString < $1.uuidString }
                let savedIDs = orders.first { $0.weekday == day }?.itemIDs ?? []
                let ordered = savedIDs + existingIDs.filter { !savedIDs.contains($0) }
                let added = items.filter { $0.weekday == day && $0.frequency == MaintenanceFrequency.weekly.rawValue }.map(\.id)
                if let order = orders.first(where: { $0.weekday == day }) { order.itemIDs = ordered + added }
                else { context.insert(WeeklyChoreOrder(weekday: day, itemIDs: ordered + added)) }
            }
            for item in items {
                context.insert(item)
                if let date { context.insert(MaintenanceRecord(date: date, item: item)) }
            }
            try context.save()
        }
        return items
    }

    static func update(
        _ item: MaintenanceItem, title: String, frequency: MaintenanceFrequency,
        weekday: Int? = nil, in context: ModelContext
    ) throws {
        let name = try validatedTitle(title)
        guard let kind = MaintenanceKind(rawValue: item.kind) else { throw MaintenanceStoreError.invalidSchedule }
        let day = try validatedWeekday(weekday, kind: kind, frequency: frequency)
        item.title = name
        item.frequency = frequency.rawValue
        item.weekday = day
        try context.save()
    }

    @discardableResult
    static func record(
        _ item: MaintenanceItem, on date: Date, now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws -> MaintenanceRecord {
        let day = try validatedDate(date, now: now, calendar: calendar)
        guard !item.isRecorded(on: day, calendar: calendar) else { throw MaintenanceStoreError.duplicateDate }
        let record = MaintenanceRecord(date: day, item: item)
        context.insert(record)
        try context.save()
        return record
    }

    /// "Set dates": one approximate completion per task, all saved together or none.
    static func recordRough(
        _ answers: [(item: MaintenanceItem, answer: RoughLastDone)], now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws {
        try context.transaction {
            for (item, answer) in answers {
                guard let days = answer.daysAgo, item.records.isEmpty,
                      let date = calendar.date(byAdding: .day, value: -days, to: now) else { continue }
                context.insert(MaintenanceRecord(date: try validatedDate(date, now: now, calendar: calendar), item: item))
            }
            try context.save()
        }
    }

    static func setArea(_ area: MaintenanceArea, for item: MaintenanceItem, in context: ModelContext) throws {
        let id = item.id
        let saved = try context.fetch(FetchDescriptor<MaintenanceItemArea>(predicate: #Predicate { $0.itemID == id }))
        if let row = saved.first { row.area = area.rawValue }
        else { context.insert(MaintenanceItemArea(itemID: id, area: area.rawValue)) }
        try context.save()
    }

    @discardableResult
    static func recordVisit(_ item: MaintenanceItem, on date: Date, confirming appointment: DoctorAppointment?,
                            now: Date = .now, calendar: Calendar = .autoupdatingCurrent,
                            in context: ModelContext) throws -> MaintenanceRecord {
        guard item.kind == MaintenanceKind.doctorVisits.rawValue,
              appointment == nil || appointment?.itemID == item.id else { throw MaintenanceStoreError.invalidSchedule }
        let day = try validatedDate(date, now: now, calendar: calendar)
        guard !item.isRecorded(on: day, calendar: calendar) else { throw MaintenanceStoreError.duplicateDate }
        let record = MaintenanceRecord(date: day, item: item)
        try context.transaction {
            context.insert(record)
            if let appointment, calendar.startOfDay(for: date) >= calendar.startOfDay(for: appointment.start) {
                context.delete(appointment)
            }
            try context.save()
        }
        return record
    }

    static func updateDate(
        _ record: MaintenanceRecord, to date: Date, now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws {
        let day = try validatedDate(date, now: now, calendar: calendar)
        guard record.item?.records.contains(where: {
            $0.id != record.id && calendar.isDate($0.date, inSameDayAs: day)
        }) != true else { throw MaintenanceStoreError.duplicateDate }
        record.date = day
        try context.save()
    }

    static func removeRecord(id: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<MaintenanceRecord>(predicate: #Predicate { $0.id == id })
        guard let record = try context.fetch(descriptor).first else { return }
        context.delete(record)
        try context.save()
    }

    static func delete(_ item: MaintenanceItem, in context: ModelContext) throws {
        let orders = try context.fetch(FetchDescriptor<WeeklyChoreOrder>())
        try context.transaction {
            for order in orders { order.itemIDs.removeAll { $0 == item.id } }
            context.delete(item)
            try context.save()
        }
    }

    static func chores(on date: Date, kind: MaintenanceKind = .chores, among items: [MaintenanceItem], orders: [WeeklyChoreOrder] = [], calendar: Calendar = .autoupdatingCurrent) -> [MaintenanceItem] {
        guard let weekday = RoutineWeekday(calendarWeekday: calendar.component(.weekday, from: date)) else { return [] }
        return weeklyChores(for: weekday.rawValue, kind: kind, among: items, orders: orders)
    }

    static func weeklyChores(for weekday: Int, kind: MaintenanceKind = .chores, among items: [MaintenanceItem], orders: [WeeklyChoreOrder]) -> [MaintenanceItem] {
        guard kind.frequencies.contains(.weekly) else { return [] }
        let ids = orders.first { $0.weekday == weekday }?.itemIDs ?? []
        let ranks = Dictionary(ids.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: min)
        return items.filter {
            $0.kind == kind.rawValue && $0.frequency == MaintenanceFrequency.weekly.rawValue && $0.weekday == weekday
        }.sorted {
            let left = ranks[$0.id] ?? Int.max
            let right = ranks[$1.id] ?? Int.max
            return left == right ? $0.id.uuidString < $1.id.uuidString : left < right
        }
    }

    @discardableResult
    static func moveWeeklyChore(_ sourceID: UUID, to targetID: UUID, in context: ModelContext) throws -> Bool {
        let items = try context.fetch(FetchDescriptor<MaintenanceItem>())
        guard sourceID != targetID, let sourceItem = items.first(where: { $0.id == sourceID }),
              let day = sourceItem.weekday, let kind = MaintenanceKind(rawValue: sourceItem.kind) else { return false }
        let orders = try context.fetch(FetchDescriptor<WeeklyChoreOrder>())
        var ids = weeklyChores(for: day, kind: kind, among: items, orders: orders).map(\.id)
        guard let source = ids.firstIndex(of: sourceID), let target = ids.firstIndex(of: targetID) else { return false }
        ids.insert(ids.remove(at: source), at: target)
        try context.transaction {
            if let order = orders.first(where: { $0.weekday == day }) {
                // Each category keeps its own relative order within the shared weekday record.
                order.itemIDs = order.itemIDs.filter { !ids.contains($0) } + ids
            }
            else { context.insert(WeeklyChoreOrder(weekday: day, itemIDs: ids)) }
            try context.save()
        }
        return true
    }

    static func setWeeklyCompletion(
        _ completed: Bool, for item: MaintenanceItem, on date: Date, now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent, in context: ModelContext
    ) throws -> MaintenanceWeekChange {
        guard let kind = MaintenanceKind(rawValue: item.kind), kind == .chores, item.frequency == MaintenanceFrequency.weekly.rawValue,
              let range = calendar.weekRange(containing: date) else { throw MaintenanceStoreError.invalidSchedule }
        if completed {
            guard !item.isRecordedThisWeek(on: date, calendar: calendar) else { return MaintenanceWeekChange() }
            let record = try record(item, on: date, now: now, calendar: calendar, in: context)
            return MaintenanceWeekChange(addedIDs: [record.id])
        }
        let records = item.records.filter { range.contains($0.date) }
        let change = MaintenanceWeekChange(removed: records.map { ($0.id, $0.date) })
        try context.transaction {
            records.forEach(context.delete)
            try context.save()
        }
        return change
    }

    static func undoWeeklyCompletion(_ change: MaintenanceWeekChange, for item: MaintenanceItem, in context: ModelContext) throws {
        try context.transaction {
            item.records.filter { change.addedIDs.contains($0.id) }.forEach(context.delete)
            for record in change.removed where !item.records.contains(where: { $0.id == record.id }) {
                context.insert(MaintenanceRecord(id: record.id, date: record.date, item: item))
            }
            try context.save()
        }
    }

    private static func validatedTitle(_ title: String) throws -> String {
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else { throw MaintenanceStoreError.emptyTitle }
        return normalized
    }

    private static func validatedWeekday(_ weekday: Int?, kind: MaintenanceKind, frequency: MaintenanceFrequency) throws -> Int? {
        guard kind.frequencies.contains(frequency) else { throw MaintenanceStoreError.invalidSchedule }
        guard frequency == .weekly else { return nil }
        guard let weekday, RoutineWeekday(rawValue: weekday) != nil else { throw MaintenanceStoreError.invalidSchedule }
        return weekday
    }

    private static func validatedDate(_ date: Date, now: Date, calendar: Calendar) throws -> Date {
        guard date.timeIntervalSinceReferenceDate.isFinite,
              calendar.startOfDay(for: date) <= calendar.startOfDay(for: now) else { throw MaintenanceStoreError.futureDate }
        return calendar.startOfDay(for: date)
    }
}
