import Foundation

struct WidgetCareItem: Codable, Equatable, Identifiable {
    let id: UUID
    let title: String
    let kind: String
    let iconName: String
    let dueDate: Date
    func daysUntilDue(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: dueDate)).day ?? 0
    }
}
