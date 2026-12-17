import Foundation

struct WidgetCard: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let iconName: String
    let completed: Int
    let total: Int
    let selectionID: UUID?

    var progress: Double {
        guard total > 0 else { return 0 }
        return min(max(Double(completed) / Double(total), 0), 1)
    }
}
