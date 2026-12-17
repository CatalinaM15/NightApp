import SwiftData

enum NightLoopSchemaV17: VersionedSchema {
    static var versionIdentifier = Schema.Version(17, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV16.models + [ExperimentPeriod.self] }
}
