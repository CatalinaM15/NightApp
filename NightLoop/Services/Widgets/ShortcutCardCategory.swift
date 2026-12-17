import AppIntents

enum ShortcutCardCategory: String, AppEnum {
    case bodyCare, exercise, hobby
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Card Category"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .bodyCare: "Body Care", .exercise: "Exercise", .hobby: "Hobby"
    ]
    var category: RotatingCardCategory {
        switch self {
        case .bodyCare: .bodyCare
        case .exercise: .exercise
        case .hobby: .hobby
        }
    }
}
