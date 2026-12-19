import SwiftData

enum NightLoopSchemaV19: VersionedSchema {
    static var versionIdentifier = Schema.Version(19, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV18.models + [ClosedDay.self] }
}
