import Foundation
import SwiftData

@MainActor
enum CalendarEventCompletionStore {
    static func moveCompletion(from originalID: String, to eventID: String, in context: ModelContext) throws {
        guard !originalID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !eventID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CocoaError(.validationMissingMandatoryProperty)
        }
        guard originalID != eventID else { return }
        let records = try context.fetch(FetchDescriptor<CalendarEventCompletion>(predicate: #Predicate { $0.eventID == originalID }))
        guard !records.isEmpty else { return }
        let destination = try context.fetch(FetchDescriptor<CalendarEventCompletion>(predicate: #Predicate { $0.eventID == eventID }))
        try context.transaction {
            if destination.isEmpty { records.first?.eventID = eventID }
            else { records.forEach(context.delete) }
            try context.save()
        }
    }

    static func setCompleted(_ completed: Bool, eventID: String, at date: Date = .now, in context: ModelContext) throws {
        try context.transaction {
            try stageCompleted(completed, eventID: eventID, at: date, in: context)
            try context.save()
        }
    }

    static func stageCompleted(_ completed: Bool, eventID: String, at date: Date = .now, in context: ModelContext) throws {
        guard !eventID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CocoaError(.validationMissingMandatoryProperty)
        }
        let records = try context.fetch(FetchDescriptor<CalendarEventCompletion>(predicate: #Predicate { $0.eventID == eventID }))
        guard records.isEmpty == completed else { return }
        if completed { context.insert(CalendarEventCompletion(eventID: eventID, completedAt: date)) }
        else { records.forEach(context.delete) }
    }
}
