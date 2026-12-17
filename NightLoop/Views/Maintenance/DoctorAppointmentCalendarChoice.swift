import Foundation

enum DoctorAppointmentCalendarChoice: String, CaseIterable, Identifiable {
    case local, create, existing

    var id: String { rawValue }
    var title: String {
        switch self {
        case .local: "Only HomeBase"
        case .create: "Save to Calendar"
        case .existing: "Link Existing Event"
        }
    }
}
