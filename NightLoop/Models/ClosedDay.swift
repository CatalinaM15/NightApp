import Foundation
import SwiftData

// A closed day means "what I didn't check, I didn't do"; a day never closed is "no data".
extension NightLoopSchemaV19 {
    @Model final class ClosedDay {
        @Attribute(.unique) var dayKey: String
        var closedAt: Date

        init(dayKey: String, closedAt: Date) {
            self.dayKey = dayKey
            self.closedAt = closedAt
        }
    }
}

typealias ClosedDay = NightLoopSchemaV19.ClosedDay
