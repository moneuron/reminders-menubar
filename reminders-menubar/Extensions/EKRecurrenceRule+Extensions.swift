import EventKit

extension EKRecurrenceRule {
    var hasNoAdditionalConstraints: Bool {
        daysOfTheWeek == nil &&
        daysOfTheMonth == nil &&
        daysOfTheYear == nil &&
        weeksOfTheYear == nil &&
        monthsOfTheYear == nil &&
        setPositions == nil
    }

    var title: String {
        switch frequency {
        case .daily:
            return interval == 1 ? "Daily" : "Every \(interval) days"
        case .weekly:
            return interval == 1 ? "Weekly" : "Every \(interval) weeks"
        case .monthly:
            return interval == 1 ? "Monthly" : "Every \(interval) months"
        case .yearly:
            return interval == 1 ? "Yearly" : "Every \(interval) years"
        @unknown default:
            return ""
        }
    }
}
