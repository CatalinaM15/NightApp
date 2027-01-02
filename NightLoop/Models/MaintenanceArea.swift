import Foundation
import SwiftData

/// Where a personal maintenance task belongs. Saved only when chosen in the editor;
/// otherwise the original tasks get theirs from their name.
enum MaintenanceArea: String, CaseIterable, Identifiable {
    case hair, skin, body, clothes, jewelry, routine, other

    var id: String { rawValue }
    var title: String {
        switch self {
        case .hair: "Hair & brows"
        case .skin: "Skin & makeup"
        case .body: "Body care"
        case .clothes: "Clothes & shoes"
        case .jewelry: "Jewelry & bags"
        case .routine: "Routine & budget"
        case .other: "Other"
        }
    }
    var iconName: String {
        switch self {
        case .hair: "scissors"
        case .skin: "sparkles"
        case .body: "drop"
        case .clothes: "tshirt"
        case .jewelry: "diamond"
        case .routine: "list.clipboard"
        case .other: "ellipsis"
        }
    }

    static func of(_ item: MaintenanceItem, saved: [MaintenanceItemArea]) -> MaintenanceArea {
        saved.first { $0.itemID == item.id }.flatMap { MaintenanceArea(rawValue: $0.area) }
            ?? defaults[item.title] ?? .other
    }

    private static let defaults: [String: MaintenanceArea] = Dictionary(uniqueKeysWithValues: [
        (MaintenanceArea.hair, [
            "Arreglar las cejas", "Limpiar los utensilios para peinar el cabello", "Cortar las puntas del cabello",
            "Retocar el color del cabello si es necesario", "Revisar el corte y el color del cabello"]),
        (.skin, [
            "Limpiar a fondo la cosmetiquera", "Reemplazar los utensilios de belleza desgastados según sea necesario",
            "Revisar las fechas de vencimiento del maquillaje y los productos para la piel",
            "Depurar maquillaje y productos de belleza", "Revisar la rutina de cuidado de la piel"]),
        (.body, ["Cambiar el cepillo de dientes o su cabezal", "Pedicura", "Reponer productos de cuidado personal"]),
        (.clothes, [
            "Revisar el estado de la ropa interior y las pijamas", "Revisar el estado de la ropa",
            "Reemplazar la ropa interior y las pijamas desgastadas", "Revisar el vestuario y el estilo personal",
            "Revisar y reemplazar los zapatos desgastados", "Revisar el estilo personal y las necesidades de vestuario"]),
        (.jewelry, ["Limpiar y organizar las joyas", "Limpiar y organizar los bolsos", "Revisar las joyas y los accesorios"]),
        (.routine, ["Revisar el presupuesto de belleza y cuidado personal", "Revisar la rutina de cuidado personal"])
    ].flatMap { area, titles in titles.map { ($0, area) } })
}

/// The rough answers offered by "Set dates".
enum RoughLastDone: String, CaseIterable, Identifiable {
    case recently = "Recently", months1to3 = "1–3 mo", months3to6 = "3–6 mo", over6 = "6+ mo", never = "Never"

    var id: String { rawValue }
    var daysAgo: Int? {
        switch self {
        case .recently: 7
        case .months1to3: 60
        case .months3to6: 135
        case .over6: 270
        case .never: nil
        }
    }
}

extension MaintenanceItem {
    func nextDueDate(calendar: Calendar = .autoupdatingCurrent) -> Date? {
        guard let last = lastRecordedDate, let days = daysUntilDue(on: last, calendar: calendar) else { return nil }
        return calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: last))
    }

    /// Share of the current cycle already gone, 0...1.
    func cycleElapsed(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Double {
        guard let last = lastRecordedDate, let length = daysUntilDue(on: last, calendar: calendar), length > 0,
              let left = daysUntilDue(on: date, calendar: calendar) else { return 0 }
        return min(max(Double(length - left) / Double(length), 0), 1)
    }

    /// Dated tasks first, soonest first; then the rest by name.
    static func dueOrder(_ a: MaintenanceItem, _ b: MaintenanceItem) -> Bool {
        switch (a.nextDueDate(), b.nextDueDate()) {
        case let (x?, y?) where x != y: x < y
        case (_?, nil): true
        case (nil, _?): false
        default: a.title.localizedStandardCompare(b.title) == .orderedAscending
        }
    }
}
