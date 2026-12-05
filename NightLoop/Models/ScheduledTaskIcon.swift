import Foundation

enum ScheduledTaskIcon: String, CaseIterable, Identifiable {
    case task = "checklist", reading = "book", work = "laptopcomputer", walking = "figure.walk"
    case exercise = "figure.run", meal = "fork.knife", coffee = "cup.and.saucer", care = "sparkles"
    case home = "house", call = "phone", creativity = "paintbrush.pointed", rest = "moon.stars"

    var id: String { rawValue }
    var title: String {
        switch self {
        case .task: "Task"
        case .reading: "Reading"
        case .work: "Work"
        case .walking: "Walking"
        case .exercise: "Exercise"
        case .meal: "Meal"
        case .coffee: "Coffee"
        case .care: "Care"
        case .home: "Home"
        case .call: "Call"
        case .creativity: "Creativity"
        case .rest: "Rest"
        }
    }
}
