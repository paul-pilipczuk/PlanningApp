import Foundation

/// A plan owns its workflow. Member tasks reference the plan by ID.
struct TaskPlan: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var description: String
    var workflow: ProgressConfiguration

    init(id: UUID = UUID(), title: String, description: String = "", workflow: ProgressConfiguration = ProgressConfiguration(isEnabled: true)) {
        self.id = id
        self.title = title
        self.description = description
        self.workflow = workflow
    }

    private enum CodingKeys: String, CodingKey { case id, title, description, workflow }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        description = try values.decodeIfPresent(String.self, forKey: .description) ?? ""
        workflow = try values.decode(ProgressConfiguration.self, forKey: .workflow)
    }
}

struct PlanTaskTransfer {
    struct StageOption {
        let label: String
        let markerID: UUID
        let workflow: ProgressConfiguration
    }

    let task: TaskItem
    let sourceWorkflow: ProgressConfiguration
    let plan: TaskPlan
    let markerID: UUID
    let stageOption: StageOption?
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
