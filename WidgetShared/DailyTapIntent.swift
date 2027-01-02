import AppIntents
import AppKit
import WidgetKit

/// Taps made on the widget wait here (one file each) until the app writes them to its database.
enum DailyTapQueue {
    static let changed = Notification.Name("com.nightloop.NightLoop.dailyTap")

    struct Tap: Codable {
        let kind: String
        let date: Date
    }

    static func directory() throws -> URL {
        try RightNowSnapshotStore.fileURL().deletingLastPathComponent().appendingPathComponent("daily-taps", isDirectory: true)
    }

    static func add(_ tap: Tap, in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = "\(Int(tap.date.timeIntervalSince1970 * 1000))-\(UUID().uuidString).json"
        try JSONEncoder().encode(tap).write(to: directory.appendingPathComponent(name), options: .atomic)
    }

    /// Oldest first; a tap leaves the queue only once `apply` succeeds.
    static func drain(_ directory: URL, apply: (Tap) throws -> Void) throws {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files.filter({ $0.pathExtension == "json" }).sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if let tap = try? JSONDecoder().decode(Tap.self, from: Data(contentsOf: file)) { try apply(tap) }
            try FileManager.default.removeItem(at: file)
        }
    }
}

/// Marks a Daily circle without bringing HomeBase forward.
struct DailyTapIntent: AppIntent {
    static var title: LocalizedStringResource = "Mark HomeBase Daily"
    static var openAppWhenRun = false
    static var isDiscoverable = false
    @Parameter(title: "Daily") var kind: String
    init() { }
    init(kind: String) { self.kind = kind }

    @MainActor func perform() async throws -> some IntentResult {
        let now = Date.now
        try DailyTapQueue.add(.init(kind: kind, date: now), in: DailyTapQueue.directory())
        let url = try RightNowSnapshotStore.fileURL()
        var snapshot = try RightNowSnapshotStore.read(from: url)
        let hour = Calendar.autoupdatingCurrent.component(.hour, from: now)
        snapshot.daily = snapshot.daily(on: now).map { $0.kind == kind ? $0.tapped(night: hour >= 17 || hour < 5) : $0 }
        snapshot.dailyDate = now
        try RightNowSnapshotStore.write(snapshot, to: url)
        DistributedNotificationCenter.default().postNotificationName(DailyTapQueue.changed, object: nil, userInfo: nil, deliverImmediately: true)
        // A closed app is started hidden, so the mark reaches the database and Reminders.
        if NSRunningApplication.runningApplications(withBundleIdentifier: "com.nightloop.NightLoop").isEmpty {
            let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.hides = true
            _ = try? await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        }
        return .result()
    }
}
