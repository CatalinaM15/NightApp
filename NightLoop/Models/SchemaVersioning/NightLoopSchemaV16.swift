import SwiftData

enum NightLoopSchemaV16: VersionedSchema {
    static var versionIdentifier = Schema.Version(16, 0, 0)
    static var models: [any PersistentModel.Type] { NightLoopSchemaV15.models + [DoctorAppointment.self] }
}
