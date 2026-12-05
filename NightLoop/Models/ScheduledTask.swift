import Foundation
import SwiftData

extension NightLoopSchemaV12 {
    @Model final class ScheduledTask {
        @Attribute(.unique) var id: UUID
        var title: String
        var iconName: String
        var startDate: Date
        var durationMinutes: Int
        var completedAt: Date?

        init(id: UUID = UUID(), title: String, iconName: String, startDate: Date, durationMinutes: Int) {
            self.id = id
            self.title = title
            self.iconName = iconName
            self.startDate = startDate
            self.durationMinutes = durationMinutes
        }

        var endDate: Date { startDate.addingTimeInterval(Double(durationMinutes) * 60) }
        var isCompleted: Bool { completedAt != nil }
    }
}

typealias ScheduledTask = NightLoopSchemaV12.ScheduledTask
