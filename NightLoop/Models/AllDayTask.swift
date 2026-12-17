import Foundation
import SwiftData

extension NightLoopSchemaV14 {
    @Model final class AllDayTask {
        @Attribute(.unique) var id: UUID
        var title: String
        var iconName: String
        var date: Date

        init(id: UUID = UUID(), title: String, iconName: String = "checklist", date: Date) {
            self.id = id
            self.title = title
            self.iconName = iconName
            self.date = date
        }
    }
}

typealias AllDayTask = NightLoopSchemaV14.AllDayTask
