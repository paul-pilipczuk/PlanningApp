import UserNotifications

enum ReminderIssue: String, Error, Codable {
    case denied, unavailable

    var message: String {
        switch self {
        case .denied: "Notifications are off for Planning."
        case .unavailable: "The reminder couldn’t be scheduled."
        }
    }
}

final class NotificationManager {
    static let shared = NotificationManager()

    private let center = UNUserNotificationCenter.current()

    private init() {}

    func schedule(for task: TaskItem) async throws {
        cancel(for: task.id)

        guard !Task.isCancelled, task.reminder.isEnabled, !task.isCompleted, !task.isArchived else { return }
        guard try await center.requestAuthorization(options: [.alert, .sound]) else { throw ReminderIssue.denied }
        try Task.checkCancellation()

        let content = UNMutableNotificationContent()
        content.title = "Task reminder"
        content.body = task.title
        content.sound = .default
        content.userInfo = ["taskID": task.id.uuidString]

        let trigger = makeTrigger(from: task.reminder)
        let request = UNNotificationRequest(
            identifier: task.id.uuidString,
            content: content,
            trigger: trigger
        )

        try await center.add(request)
        if Task.isCancelled { cancel(for: task.id) }
    }

    func cancel(for taskID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [taskID.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: [taskID.uuidString])
    }

    func makeTrigger(from settings: ReminderSettings) -> UNCalendarNotificationTrigger {
        var components = DateComponents()
        components.hour = settings.hour
        components.minute = settings.minute

        if settings.frequency == .weekly {
            components.weekday = settings.weekday
        }

        if settings.repeatsUntilCompleted {
            return UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        }

        let nextDate = nextDate(for: components)
        let nextComponents = Calendar.current.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .weekday],
            from: nextDate
        )
        return UNCalendarNotificationTrigger(dateMatching: nextComponents, repeats: false)
    }

    private func nextDate(for components: DateComponents) -> Date {
        Calendar.current.nextDate(
            after: Date(),
            matching: components,
            matchingPolicy: .nextTime,
            direction: .forward
        ) ?? Date().addingTimeInterval(60)
    }
}
