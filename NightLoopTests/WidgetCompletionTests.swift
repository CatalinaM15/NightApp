import Foundation
import SwiftData
import Testing
@testable import NightLoop

@MainActor
@Suite("Widget completion actions")
struct WidgetCompletionTests {
    @Test func cardActionsAreIdempotentAndRejectStaleDays() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let now = Date.now
        let card = SlotSelectionHistory(category: .hobby, optionName: "Reading", date: now)
        context.insert(card)
        try context.save()
        let action = HomeBaseWidgetLink.page("cards", id: card.id, complete: true, date: now)
        try WidgetCompletionHandler.apply(action, in: context, now: now)
        try WidgetCompletionHandler.apply(action, in: context, now: now)
        #expect(card.completedAt == now)
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
        try WidgetCompletionHandler.apply(HomeBaseWidgetLink.page("cards", id: card.id, complete: false, date: tomorrow), in: context, now: now)
        #expect(card.completedAt == now)
        try WidgetCompletionHandler.apply(HomeBaseWidgetLink.page("cards", id: card.id, complete: false, date: now), in: context, now: now)
        #expect(card.completedAt == nil)
    }

    @Test func careActionsRespectKindHistoryAndWeeklyExclusions() throws {
        let container = try ModelContainerFactory.makeContainer(inMemory: true)
        let context = container.mainContext
        let now = Date.now
        let old = Calendar.current.date(byAdding: .month, value: -2, to: now)!
        let chore = try MaintenanceStore.create(title: "Filter", kind: .chores, frequency: .monthly, lastDate: old, in: context)
        let fresh = try MaintenanceStore.create(title: "New", kind: .chores, frequency: .monthly, in: context)
        let weekly = try MaintenanceStore.create(title: "Weekly", kind: .chores, frequency: .weekly, weekday: 0, lastDate: old, in: context)
        let doctor = try MaintenanceStore.create(title: "Doctor", kind: .doctorVisits, frequency: .yearly, lastDate: old, in: context)
        for item in [chore, fresh, weekly, doctor] {
            let url = HomeBaseWidgetLink.page(item.kind, id: item.id, complete: true, date: now)
            try WidgetCompletionHandler.apply(url, in: context, now: now)
            try WidgetCompletionHandler.apply(url, in: context, now: now)
        }
        #expect(chore.records.count == 2)
        #expect(fresh.records.isEmpty)
        #expect(weekly.records.count == 1)
        #expect(doctor.records.count == 1)
    }

    @Test func dueDatesChangeAtMidnight() {
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.startOfDay(for: .now)
        let item = WidgetCareItem(id: UUID(), title: "Care", kind: "chores", iconName: "house", dueDate: day)
        #expect(item.daysUntilDue(at: day, calendar: calendar) == 0)
        #expect(item.daysUntilDue(at: calendar.date(byAdding: .day, value: 1, to: day)!, calendar: calendar) == -1)
    }
}
