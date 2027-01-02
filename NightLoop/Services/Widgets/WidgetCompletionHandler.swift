import Foundation
import SwiftData

@MainActor
enum WidgetCompletionHandler {
    static func apply(_ url: URL, in context: ModelContext, now: Date = .now) throws {
        guard url.scheme == "homebase", let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        func value(_ name: String) -> String? { components.queryItems?.first { $0.name == name }?.value }
        if url.host == "daily" {
            guard let kind = value("kind"), let rawDate = value("date"), let timestamp = Double(rawDate), timestamp.isFinite,
                  Calendar.autoupdatingCurrent.isDate(Date(timeIntervalSince1970: timestamp), inSameDayAs: now) else { return }
            try DailyWidgetState(context: context, date: now)?.tap(kind, at: now)
            return
        }
        guard let complete = value("complete"), ["true", "false"].contains(complete),
              let rawID = value("id"), let id = UUID(uuidString: rawID),
              let rawDate = value("date"), let timestamp = Double(rawDate), timestamp.isFinite,
              Calendar.autoupdatingCurrent.isDate(Date(timeIntervalSince1970: timestamp), inSameDayAs: now) else { return }
        if url.host == "cards" {
            let selections = try context.fetch(FetchDescriptor<SlotSelectionHistory>())
            guard let selection = selections.first(where: { $0.id == id }),
                  Calendar.autoupdatingCurrent.isDate(selection.date, inSameDayAs: now) else { return }
            if complete == "true" { try TodayCardsStore.complete(selection, at: now, in: context) }
            else { try TodayCardsStore.undoCompletion(selection, in: context) }
        } else if let kind = url.host.flatMap(MaintenanceKind.init(rawValue:)), kind != .doctorVisits, complete == "true" {
            let items = try context.fetch(FetchDescriptor<MaintenanceItem>())
            guard let item = items.first(where: { $0.id == id && $0.kind == kind.rawValue }),
                  item.lastRecordedDate != nil, item.frequency != MaintenanceFrequency.weekly.rawValue,
                  !item.isRecorded(on: now) else { return }
            _ = try MaintenanceStore.record(item, on: now, in: context)
        }
    }
}
