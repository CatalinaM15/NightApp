import SwiftData

enum NightLoopSchemaV14: VersionedSchema {
    static var versionIdentifier = Schema.Version(14, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV13.models + [AllDayTask.self] }
}
