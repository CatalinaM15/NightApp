import AppIntents

enum ShortcutHomeBasePage: String, AppEnum {
    case timeline, cards, chores, personalMaintenance, doctorVisits
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "HomeBase Page"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .timeline: "Timeline", .cards: "Today’s Cards", .chores: "Chores", .personalMaintenance: "Personal Maintenance", .doctorVisits: "Doctor Visits"
    ]
}
