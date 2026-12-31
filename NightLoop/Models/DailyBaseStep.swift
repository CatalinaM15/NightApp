import Foundation
import SwiftData

extension NightLoopSchemaV20 {
    /// Which Daily step fills each fixed place of the minimum day.
    @Model final class DailyBaseStep {
        @Attribute(.unique) var slot: String
        var stepID: UUID

        init(slot: String, stepID: UUID) {
            self.slot = slot
            self.stepID = stepID
        }
    }

    @Model final class WaterDay {
        @Attribute(.unique) var dayKey: String
        var glasses: Int

        init(dayKey: String, glasses: Int) {
            self.dayKey = dayKey
            self.glasses = glasses
        }
    }
}

typealias DailyBaseStep = NightLoopSchemaV20.DailyBaseStep
typealias WaterDay = NightLoopSchemaV20.WaterDay
