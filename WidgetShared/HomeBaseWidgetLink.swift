import Foundation

enum HomeBaseWidgetLink {
    static func page(_ name: String, id: UUID? = nil, complete: Bool? = nil, date: Date = .now) -> URL {
        var components = URLComponents()
        components.scheme = "homebase"
        components.host = name
        components.queryItems = [URLQueryItem(name: "date", value: String(date.timeIntervalSince1970))]
        if let id { components.queryItems?.append(URLQueryItem(name: "id", value: id.uuidString)) }
        if let complete { components.queryItems?.append(URLQueryItem(name: "complete", value: String(complete))) }
        return components.url!
    }
    static func daily(_ kind: String, date: Date = .now) -> URL {
        var components = URLComponents(url: page("daily", date: date), resolvingAgainstBaseURL: false)!
        components.queryItems?.append(URLQueryItem(name: "kind", value: kind))
        return components.url!
    }
    static func timeline(on date: Date, addTask: Bool = false) -> URL {
        var components = URLComponents()
        components.scheme = "homebase"
        components.host = "timeline"
        components.queryItems = [URLQueryItem(name: "date", value: String(date.timeIntervalSince1970))]
        if addTask { components.queryItems?.append(URLQueryItem(name: "action", value: "add-task")) }
        return components.url!
    }

    static func shouldAddTask(from url: URL) -> Bool {
        timelineDate(from: url) != nil && URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.contains(where: { $0.name == "action" && $0.value == "add-task" }) == true
    }

    static func timelineDate(from url: URL) -> Date? {
        guard url.scheme == "homebase", url.host == "timeline",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let value = components.queryItems?.first(where: { $0.name == "date" })?.value,
              let timestamp = Double(value), timestamp.isFinite else { return nil }
        let date = Date(timeIntervalSince1970: timestamp)
        return date >= .distantPast && date <= .distantFuture ? date : nil
    }
}
