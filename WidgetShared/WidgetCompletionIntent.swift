import AppIntents
import AppKit

struct WidgetCompletionIntent: AppIntent {
    static var title: LocalizedStringResource = "Update HomeBase completion"
    static var openAppWhenRun = true
    @Parameter(title: "Action URL") var actionURL: String
    init() { }
    init(url: URL) { actionURL = url.absoluteString }
    @MainActor func perform() async throws -> some IntentResult {
        guard let url = URL(string: actionURL), url.scheme == "homebase",
              ["cards", "chores", "personalMaintenance", "daily"].contains(url.host ?? "") else {
            throw CocoaError(.validationMissingMandatoryProperty)
        }
        guard NSWorkspace.shared.open(url) else { throw CocoaError(.fileNoSuchFile) }
        return .result()
    }
}
