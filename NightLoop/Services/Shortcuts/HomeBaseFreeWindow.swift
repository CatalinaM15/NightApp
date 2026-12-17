import AppIntents

struct HomeBaseFreeWindow: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Free Window"
    static var defaultQuery = HomeBaseFreeWindowQuery()
    var id: String { "\(start.timeIntervalSince1970)/\(end.timeIntervalSince1970)" }
    @Property(title: "Start") var start: Date
    @Property(title: "End") var end: Date
    @Property(title: "Minutes") var minutes: Int
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(minutes) minutes", subtitle: "\(start.formatted(date: .omitted, time: .shortened))–\(end.formatted(date: .omitted, time: .shortened))")
    }
    init(start: Date, end: Date) {
        self.start = start; self.end = end
        minutes = Int(end.timeIntervalSince(start) / 60)
    }
}
