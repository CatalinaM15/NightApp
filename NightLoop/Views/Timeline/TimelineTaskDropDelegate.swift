import SwiftUI
import UniformTypeIdentifiers

struct TimelineTaskDropDelegate: DropDelegate {
    let source: ScheduledTaskOccurrence?
    let token: UUID
    let segment: DayTimelineSegment
    let height: Double
    let date: Date
    @Binding var proposal: ScheduledTaskDropProposal?
    let accept: (String, Date) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        source != nil && info.hasItemsConforming(to: [UTType.text])
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        guard validateDrop(info: info), let next = proposed(at: info.location.y) else { return DropProposal(operation: .forbidden) }
        if proposal != next { proposal = next }
        return DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        if proposal?.targetID == segment.id { proposal = nil }
    }

    func performDrop(info: DropInfo) -> Bool {
        guard validateDrop(info: info), let next = proposed(at: info.location.y),
              let provider = info.itemProviders(for: [UTType.text]).first else { return false }
        let expected = "\(token.uuidString):\(next.occurrenceID)"
        proposal = nil
        provider.loadObject(ofClass: NSString.self) { value, error in
            guard error == nil, let payload = value as? String, payload == expected else { return }
            Task { @MainActor in accept(next.occurrenceID, next.startDate) }
        }
        return true
    }

    private func proposed(at y: Double) -> ScheduledTaskDropProposal? {
        guard let source, height > 0,
              let start = try? ScheduledTaskRescheduling.proposedStart(in: segment, fraction: y / height, on: date) else { return nil }
        return ScheduledTaskDropProposal(occurrenceID: source.id, targetID: segment.id, startDate: start)
    }
}
