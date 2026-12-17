import SwiftData

enum NightLoopSchemaV18: VersionedSchema {
    static var versionIdentifier = Schema.Version(18, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV17.models + [HabitPlanLink.self] }
}
