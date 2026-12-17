import AppIntents
import SwiftData

struct HomeBaseTaskQuery: EntityStringQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [HomeBaseTaskEntity] {
        let container = try ModelContainerFactory.automationContainer()
        return try identifiers.compactMap { try PlanningShortcutService.entity(id: $0, in: container.mainContext) }
    }

    @MainActor func suggestedEntities() async throws -> [HomeBaseTaskEntity] {
        let container = try ModelContainerFactory.automationContainer()
        return try PlanningShortcutService.tasks(on: .now, in: container.mainContext)
    }

    @MainActor func entities(matching string: String) async throws -> [HomeBaseTaskEntity] {
        try await suggestedEntities().filter { $0.title.localizedStandardContains(string) }
    }
}
