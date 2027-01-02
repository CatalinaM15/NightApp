import Foundation

enum RightNowSnapshotStore {
    static let widgetKind = "HomeBase.RightNow"

    static func fileURL(bundle: Bundle = .main) throws -> URL {
        guard let group = bundle.object(forInfoDictionaryKey: "HomeBaseAppGroup") as? String,
              group.range(of: "^[A-Z0-9]{10}\\.", options: .regularExpression) != nil else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSLocalizedDescriptionKey: "Choose the same Apple Developer team for HomeBase and HomeBaseWidgets in Xcode to enable widget sharing."])
        }
        guard let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        return directory.appendingPathComponent("right-now-v1.json")
    }

    static func read(from url: URL) throws -> RightNowSnapshot {
        try JSONDecoder().decode(RightNowSnapshot.self, from: Data(contentsOf: url))
    }

    @discardableResult
    static func write(_ snapshot: RightNowSnapshot, to url: URL) throws -> Bool {
        if let old = try? read(from: url), old.version == snapshot.version,
           old.validUntil == snapshot.validUntil, old.timeZoneIdentifier == snapshot.timeZoneIdentifier,
           old.calendarAvailable == snapshot.calendarAvailable, old.activities == snapshot.activities,
           old.careItems == snapshot.careItems, old.cards == snapshot.cards, old.cardsDate == snapshot.cardsDate,
           old.allDayTasks == snapshot.allDayTasks, old.daily == snapshot.daily, old.dailyDate == snapshot.dailyDate { return false }
        let data = try JSONEncoder().encode(snapshot)
        try data.write(to: url, options: .atomic)
        return true
    }
}
