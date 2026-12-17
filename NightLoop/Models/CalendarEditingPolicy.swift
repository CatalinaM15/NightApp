import Foundation

struct CalendarEditingPolicy: Codable, Equatable {
    static let storageKey = "calendarEditingPolicy"
    var isLocked = true
    var unlockedCalendars: Set<String> = []

    init() {}

    init(storedValue: String) {
        self = storedValue.data(using: .utf8).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self()
    }

    var storedValue: String {
        String(data: (try? JSONEncoder().encode(self)) ?? Data(), encoding: .utf8) ?? ""
    }

    func allowsEditing(_ calendarID: String, writable: Bool) -> Bool {
        writable && !isLocked && unlockedCalendars.contains(calendarID)
    }
}
