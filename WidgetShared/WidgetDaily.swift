import Foundation

/// One circle of the small Daily widget.
struct WidgetDaily: Codable, Equatable {
    let kind: String
    let title: String
    let iconName: String
    /// 0...1 of the ring.
    var progress: Double
    /// Where the arc starts: the night half when only the night is done.
    var startsAtBottom = false
    /// What one tap adds to the ring; 0 means only the app can mark it (no exercise activity chosen).
    var step = 1.0

    /// What the widget shows right after a tap, until the app publishes the real state.
    func tapped(night: Bool) -> WidgetDaily {
        var next = self
        if progress >= 1 { if kind != "water" { next.progress = 0 } }
        else { next.progress = min(1, progress + step) }
        if progress == 0, next.progress < 1 { next.startsAtBottom = !night }
        return next
    }
}
