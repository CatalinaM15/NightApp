import Foundation
import SwiftData

enum NightLoopSchemaV21: VersionedSchema {
    static var versionIdentifier = Schema.Version(21, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV20.models + [MaintenanceItemArea.self] }

    // Its own entity, not a field on MaintenanceItem: every version since V7 shares that class,
    // so changing it would leave existing stores matching no version.
    // shortcut: a deleted task leaves its row behind, unused; clean up if areas ever get listed on their own.
    @Model final class MaintenanceItemArea {
        @Attribute(.unique) var itemID: UUID
        var area: String

        init(itemID: UUID, area: String) {
            self.itemID = itemID
            self.area = area
        }
    }
}

typealias MaintenanceItemArea = NightLoopSchemaV21.MaintenanceItemArea
