import Foundation
import SwiftData

// Kept beside the step, like DailyCareStepGroup, so routine schemas and completion identities stay intact.
extension NightLoopSchemaV18 {
    @Model final class HabitPlanLink {
        @Attribute(.unique) var stepID: UUID
        var habitID: String
        var trialStartDate: Date?
        var trialDays: Int?

        init(stepID: UUID, habitID: String, trialStartDate: Date? = nil, trialDays: Int? = nil) {
            self.stepID = stepID
            self.habitID = habitID
            self.trialStartDate = trialStartDate
            self.trialDays = trialDays
        }
    }
}

typealias HabitPlanLink = NightLoopSchemaV18.HabitPlanLink
