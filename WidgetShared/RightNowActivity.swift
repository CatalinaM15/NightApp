import Foundation

struct RightNowActivity: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let iconName: String
    let startDate: Date
    let endDate: Date
}
