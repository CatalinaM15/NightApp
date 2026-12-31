import AppKit
import SwiftUI

enum JournalPalette {
    static let leatherTop = adaptive(light: 0x6E2430, dark: 0x6E2430)
    static let leatherBottom = adaptive(light: 0x6E2430, dark: 0x6E2430)
    static let card = adaptive(light: 0xDFCAA9, dark: 0xDFCAA9)
    static let cardOpaque = adaptive(light: 0xDFCAA9, dark: 0xDFCAA9)
    static let raised = adaptive(light: 0x812A3A, dark: 0x591823)
    static let ink = adaptive(light: 0xFFF4DE, dark: 0xFAEED6)
    static let secondaryInk = adaptive(light: 0xE2C9B8, dark: 0xD5BCAE)
    static let paperInk = adaptive(light: 0x3F271E, dark: 0x342018)
    static let paperSecondaryInk = adaptive(light: 0x63483C, dark: 0x63483C) // 5.2:1 on the paper card; 0x715448 was 4.3:1
    static let paperRule = adaptive(light: 0xB99B70, dark: 0xA8895F)
    static let trackRule = adaptive(light: 0xA88A62, dark: 0xA88A62) // edge of an empty bar, 2:1 on the paper card
    static let ember = adaptive(light: 0xF3BC72, dark: 0xE5A45E)
    static let headerGold = adaptive(light: 0xF4C97A, dark: 0xF4C97A)
    static let rule = adaptive(light: 0xA5505C, dark: 0x792B38)
    static let paperCompletion = raised
    static let success = adaptive(light: 0xBFD18B, dark: 0xB5C986)
    static let danger = adaptive(light: 0xFFB0A8, dark: 0xF3A49D)
    static let plannerCream = adaptive(light: 0xF7F3EC, dark: 0xEFE6D8)
    static let plannerBorder = adaptive(light: 0xE2D6C3, dark: 0xCDBA9D)
    static let dayMarker = adaptive(light: 0xA96850, dark: 0xA96850)
    static let plannerAccent = adaptive(light: 0x6E2430, dark: 0x6E2430)
    static let plannerSheet = adaptive(light: 0xF2E9DB, dark: 0xE5D5BD)
    static let timelineTan = adaptive(light: 0xC09A78, dark: 0xB58D6B)
    static let timelineTerracotta = adaptive(light: 0xA96850, dark: 0x9B5D46)
    static let timePickerCream = adaptive(light: 0xFAF6F0, dark: 0xFAF6F0)
    static let timelineElapsed = adaptive(light: 0x8C3B47, dark: 0x8C3B47)
    static let timelineRemaining = adaptive(light: 0xC5A67E, dark: 0xC5A67E)

    static func projectAccent(for tag: String?) -> Color {
        switch tag {
        case "ember": adaptive(light: 0xF29B62, dark: 0xEEA166)
        case "gold": adaptive(light: 0xE9C46A, dark: 0xE6C674)
        case "forest": adaptive(light: 0x82A879, dark: 0x8FB387)
        case "slate": adaptive(light: 0xA5AFBB, dark: 0xABB4BF)
        default: adaptive(light: 0xE98593, dark: 0xDE7C8A)
        }
    }

    static func calendarAccent(for identifier: String) -> Color {
        // shortcut: calendar accents can repeat; add saved color choices if more separation is needed.
        let colors = [plannerAccent, timelineTerracotta, paperSecondaryInk, raised, timelineTan, paperInk]
        let hash = identifier.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        return colors[Int(hash % UInt64(colors.count))]
    }

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let match = appearance.bestMatch(from: [.aqua, .darkAqua])
            return nsColor(hex: match == .darkAqua ? dark : light)
        })
    }

    private static func nsColor(hex: Int) -> NSColor {
        NSColor(
            calibratedRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

enum JournalTypography {
    static let journalTitle = Font.system(.largeTitle, design: .rounded, weight: .semibold)
    static let sectionTitle = Font.system(.title3, design: .rounded, weight: .semibold)
    static let date = Font.system(.subheadline, design: .rounded, weight: .medium)
    static let eyebrow = Font.system(.caption2, design: .rounded, weight: .bold)
}
