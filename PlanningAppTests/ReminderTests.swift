import XCTest
import UserNotifications
@testable import PlanningApp

@MainActor
final class ReminderTests: XCTestCase {
    func testWeeklyTriggerUsesSelectedWeekdayHourAndMinute() {
        var settings = ReminderSettings(hour: 9, minute: 45, weekday: 6)
        settings.isEnabled = true
        settings.frequency = .weekly
        let trigger = NotificationManager.shared.makeTrigger(from: settings)
        XCTAssertEqual(trigger.dateComponents.weekday, 6)
        XCTAssertEqual(trigger.dateComponents.hour, 9)
        XCTAssertEqual(trigger.dateComponents.minute, 45)
        XCTAssertTrue(trigger.repeats)
    }

    func testDailyTriggerDoesNotRestrictWeekday() {
        var settings = ReminderSettings(hour: 16, minute: 20, weekday: 6)
        settings.isEnabled = true
        settings.frequency = .daily
        let trigger = NotificationManager.shared.makeTrigger(from: settings)
        XCTAssertNil(trigger.dateComponents.weekday)
        XCTAssertEqual(trigger.dateComponents.hour, 16)
        XCTAssertEqual(trigger.dateComponents.minute, 20)
    }

    func testWeeklyScheduleSurvivesSaveAndReload() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("tasks.json")
        let store = TaskStore(storageURL: url, notifications: nil)
        var settings = ReminderSettings(hour: 18, minute: 35, weekday: 3)
        settings.isEnabled = true
        settings.frequency = .weekly
        XCTAssertTrue(store.add(title: "Weekly task", description: "", groupID: nil, reminder: settings))
        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertEqual(reopened.incompleteTasks.first?.reminder, settings)
    }
}

extension ReminderTests {
    func testSchedulingFailureKeepsSavedTaskAndClearsAfterRetry() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scheduler = FailingScheduler()
        let store = TaskStore(storageURL: folder.appendingPathComponent("tasks.json"), notifications: scheduler)
        XCTAssertTrue(store.add(title: "Collect parcel", description: "", groupID: nil, reminder: ReminderSettings(isEnabled: true)))
        let task = try XCTUnwrap(store.tasks.first)
        await store.waitForReminder(for: task.id)
        XCTAssertEqual(store.reminderIssues[task.id], .denied)
        XCTAssertTrue(task.reminder.isEnabled)
        scheduler.failure = .unavailable
        store.retryReminder(for: task.id)
        await store.waitForReminder(for: task.id)
        XCTAssertEqual(store.reminderIssues[task.id], .unavailable)
        scheduler.failure = nil
        store.retryReminder(for: task.id)
        await store.waitForReminder(for: task.id)
        XCTAssertNil(store.reminderIssues[task.id])
        XCTAssertNil(store.reminderNoticeID)
    }

    func testNotificationWaitsForOpenDraft() {
        let router = ReminderNavigation()
        let taskID = UUID(), sheet = UUID()
        router.presentations.insert(sheet)
        router.open(taskID)
        XCTAssertNil(router.readyTaskID)
        router.presentations.remove(sheet)
        XCTAssertEqual(router.readyTaskID, taskID)
    }
}

@MainActor
private final class FailingScheduler: TaskNotificationScheduling {
    var failure: ReminderIssue? = .denied
    func schedule(for task: TaskItem) async throws { if let failure { throw failure } }
    func cancel(for taskID: UUID) {}
}
