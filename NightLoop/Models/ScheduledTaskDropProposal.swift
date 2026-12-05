import Foundation

struct ScheduledTaskDropProposal: Equatable {
    let occurrenceID: String
    let targetID: String
    let startDate: Date
}
