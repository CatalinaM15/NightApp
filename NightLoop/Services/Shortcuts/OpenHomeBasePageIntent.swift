import AppIntents
import AppKit

struct OpenHomeBasePageIntent: AppIntent {
    static var title: LocalizedStringResource = "Open HomeBase Page"
    static var openAppWhenRun = true
    @Parameter(title: "Page", default: .timeline) var page: ShortcutHomeBasePage
    @Parameter(title: "Day") var date: Date?
    @MainActor func perform() async throws -> some IntentResult {
        let day = date ?? .now
        let url = page == .timeline ? HomeBaseWidgetLink.timeline(on: day) : HomeBaseWidgetLink.page(page.rawValue, date: day)
        guard NSWorkspace.shared.open(url) else { throw CocoaError(.fileNoSuchFile) }
        return .result()
    }
}
