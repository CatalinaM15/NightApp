import WidgetKit

struct RightNowProvider: TimelineProvider {
    func placeholder(in context: Context) -> RightNowEntry {
        let now = Date.now
        let activity = RightNowActivity(id: "preview", title: "Reading", iconName: "book", startDate: now, endDate: now.addingTimeInterval(1800))
        let next = RightNowActivity(id: "next-preview", title: "Afternoon walk", iconName: "figure.walk", startDate: now.addingTimeInterval(3600), endDate: now.addingTimeInterval(5400))
        var snapshot = RightNowSnapshot(version: 1, updatedAt: now, validUntil: now.addingTimeInterval(86400), timeZoneIdentifier: TimeZone.autoupdatingCurrent.identifier,
            calendarAvailable: true, activities: [activity, next])
        snapshot.cardsDate = now
        snapshot.cards = [WidgetCard(id: "bodyCare", title: "Skincare", iconName: "sparkles", completed: 0, total: 1, selectionID: nil),
            WidgetCard(id: "exercise", title: "Walk", iconName: "figure.walk", completed: 1, total: 1, selectionID: nil),
            WidgetCard(id: "hobby", title: "Reading", iconName: "book", completed: 0, total: 1, selectionID: nil)]
        snapshot.careItems = [WidgetCareItem(id: UUID(), title: "Replace toothbrush", kind: "personalMaintenance", iconName: "person.crop.circle", dueDate: now.addingTimeInterval(-172800)),
            WidgetCareItem(id: UUID(), title: "Haircut", kind: "personalMaintenance", iconName: "person.crop.circle", dueDate: now.addingTimeInterval(259200))]
        return RightNowEntry(date: now, state: snapshot.state(at: now), snapshot: snapshot)
    }

    func getSnapshot(in context: Context, completion: @escaping (RightNowEntry) -> Void) {
        if context.isPreview { completion(placeholder(in: context)); return }
        let now = Date.now
        let snapshot = try? RightNowSnapshotStore.read(from: RightNowSnapshotStore.fileURL())
        completion(RightNowEntry(date: now, state: snapshot?.state(at: now), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RightNowEntry>) -> Void) {
        let now = Date.now
        let snapshot = try? RightNowSnapshotStore.read(from: RightNowSnapshotStore.fileURL())
        let dates = [now] + (snapshot?.transitionDates(after: now) ?? [])
        let entries = dates.map { RightNowEntry(date: $0, state: snapshot?.state(at: $0), snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}
