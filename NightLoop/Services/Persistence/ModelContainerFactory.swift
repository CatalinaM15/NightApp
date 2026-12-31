import Foundation
import SwiftData

@MainActor
enum ModelContainerFactory {
    private static var liveContainer: ModelContainer?
    /// The test host launches this app; nothing it does may reach the real database.
    static let isTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    static func automationContainer() throws -> ModelContainer {
        if let liveContainer { return liveContainer }
        return try makeContainer()
    }
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let inMemory = inMemory || isTesting
        let schema = Schema(versionedSchema: NightLoopSchemaV20.self)
        let configuration = ModelConfiguration(
            "NightLoopLocal",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )

        let container = try ModelContainer(
            for: schema,
            migrationPlan: NightLoopMigrationPlan.self,
            configurations: configuration
        )
        try PersistenceMaintenance.removeOrphans(in: container.mainContext)
        if !inMemory {
            try TodayCardsStore.bootstrap(in: container.mainContext)
        }
        if !inMemory { liveContainer = container }
        return container
    }
}
