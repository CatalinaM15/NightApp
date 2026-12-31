import AppIntents

enum ShortcutHomeBasePage: String, AppEnum {
    case timeline, cards, personalMaintenance, doctorVisits
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "HomeBase Page"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .timeline: "Timeline", .cards: "Today’s Cards", .personalMaintenance: "Personal Maintenance", .doctorVisits: "Doctor Visits"
    ]
}
