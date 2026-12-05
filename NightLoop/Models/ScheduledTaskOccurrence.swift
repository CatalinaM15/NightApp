import Foundation

struct ScheduledTaskOccurrence: Identifiable {
    let task: ScheduledTask
    let originDate: Date
    let dayKey: String
    var draft: ScheduledTaskDraft
    let completedAt: Date?
    let isRecurring: Bool
    var id: String { "\(task.id.uuidString)-\(dayKey)" }
    var isCompleted: Bool { completedAt != nil }
}
