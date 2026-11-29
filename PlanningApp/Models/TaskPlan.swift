import Foundation

/// A plan owns its workflow. Member tasks reference the plan by ID.
struct TaskPlan: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var workflow: ProgressConfiguration

    init(id: UUID = UUID(), title: String, workflow: ProgressConfiguration = ProgressConfiguration(isEnabled: true)) {
        self.id = id
        self.title = title
        self.workflow = workflow
    }
}

/// A Gregorian calendar day that stays the same when the device changes time zones.
struct TaskDueDate: Codable, Equatable {
    let year: Int
    let month: Int
    let day: Int

    init(_ date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        year = calendar.component(.year, from: date)
        month = calendar.component(.month, from: date)
        day = calendar.component(.day, from: date)
    }
}
