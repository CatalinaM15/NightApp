import Foundation

struct PlanningNotification: Equatable {
    let id: String
    let title: String
    let body: String
    let date: Date
    let destination: String
    let timelineDate: Date?
}
