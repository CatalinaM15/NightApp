import SwiftData

enum NightLoopSchemaV15: VersionedSchema {
    static var versionIdentifier = Schema.Version(15, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV14.models + [CalendarEventCompletion.self] }
}
