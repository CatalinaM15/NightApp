import Foundation
import SwiftData

extension NightLoopSchemaV15 {
    @Model final class CalendarEventCompletion {
        @Attribute(.unique) var eventID: String
        var completedAt: Date

        init(eventID: String, completedAt: Date) {
            self.eventID = eventID
            self.completedAt = completedAt
        }
    }
}

typealias CalendarEventCompletion = NightLoopSchemaV15.CalendarEventCompletion
