import SwiftData

enum NightLoopSchemaV13: VersionedSchema {
    static var versionIdentifier = Schema.Version(13, 0, 0)
    static var models: [any PersistentModel.Type] {
        NightLoopSchemaV12.models + [ScheduledTaskSchedule.self, ScheduledTaskOccurrenceRecord.self]
    }
}
