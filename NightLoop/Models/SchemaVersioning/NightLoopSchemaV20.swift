import SwiftData

enum NightLoopSchemaV20: VersionedSchema {
    static var versionIdentifier = Schema.Version(20, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV19.models + [DailyBaseStep.self, WaterDay.self] }
}
