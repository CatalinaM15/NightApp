import AppIntents

struct HomeBaseFreeWindowQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [HomeBaseFreeWindow] {
        identifiers.compactMap { id in
            let parts = id.split(separator: "/")
            guard parts.count == 2, let start = Double(parts[0]), let end = Double(parts[1]),
                  start.isFinite, end.isFinite, start < end,
                  start >= Date.distantPast.timeIntervalSince1970, end <= Date.distantFuture.timeIntervalSince1970 else { return nil }
            return HomeBaseFreeWindow(start: Date(timeIntervalSince1970: start), end: Date(timeIntervalSince1970: end))
        }
    }
}
