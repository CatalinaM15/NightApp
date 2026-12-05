import SwiftData

enum NightLoopSchemaV12: VersionedSchema {
    static var versionIdentifier = Schema.Version(12, 0, 0)
    static var models: [any PersistentModel.Type] {
        NightLoopSchemaV11.models + [ScheduledTask.self]
    }
}
