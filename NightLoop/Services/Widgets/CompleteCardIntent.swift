import AppIntents
import SwiftData

struct CompleteCardIntent: AppIntent {
    static var title: LocalizedStringResource = "Complete Today’s Card"
    static var description = IntentDescription("Complete the selected Body Care, Exercise, or Hobby activity for today.")
    @Parameter(title: "Category") var category: ShortcutCardCategory
    @Parameter(title: "Completed", default: true) var completed: Bool

    @MainActor func perform() async throws -> some IntentResult {
        let container = try ModelContainerFactory.automationContainer()
        let context = container.mainContext
        let options = try context.fetch(FetchDescriptor<CardOption>())
        let history = try context.fetch(FetchDescriptor<SlotSelectionHistory>())
        guard let selection = try TodayCardsStore.resolveSelection(category: category.category, on: .now,
            options: options, history: history, in: context) else {
            throw CocoaError(.validationMissingMandatoryProperty, userInfo: [NSLocalizedDescriptionKey: "Choose an activity for this card in HomeBase first."])
        }
        if completed { try TodayCardsStore.complete(selection, in: context) }
        else { try TodayCardsStore.undoCompletion(selection, in: context) }
        await PlanningShortcutService.refreshOutputs(in: context)
        return .result()
    }
}
