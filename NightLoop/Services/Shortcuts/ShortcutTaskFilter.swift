import AppIntents

enum ShortcutTaskFilter: String, AppEnum {
    case all, unfinished, completed, allDay
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Task Filter"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .all: "All", .unfinished: "Unfinished timed tasks", .completed: "Completed timed tasks", .allDay: "All-day tasks"
    ]
}
