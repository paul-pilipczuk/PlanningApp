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
        let url = folder.appendingPathComponent("tasks.json")
        let reopened = TaskStore(storageURL: url, notifications: scheduler)
        XCTAssertEqual(reopened.reminderIssues[task.id], .unavailable)
        XCTAssertEqual(reopened.reminderNoticeID, task.id)
        scheduler.failure = nil
        reopened.retryReminder(for: task.id)
        await reopened.waitForReminder(for: task.id)
        XCTAssertNil(reopened.reminderIssues[task.id])
        XCTAssertNil(reopened.reminderNoticeID)
        XCTAssertTrue(TaskStore(storageURL: url, notifications: scheduler).reminderIssues.isEmpty)
    }

    func testCompletingTaskClearsSavedIssueOnlyAfterSuccessfulSave() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var refuseWrite = false
        let store = TaskStore(storageURL: url, notifications: FailingScheduler(), write: { data, url in
            if refuseWrite { throw CocoaError(.fileWriteOutOfSpace) }
            try data.write(to: url, options: .atomic)
        })
        XCTAssertTrue(store.add(title: "Return book", description: "", groupID: nil, reminder: ReminderSettings(isEnabled: true)))
        let id = try XCTUnwrap(store.tasks.first?.id)
        await store.waitForReminder(for: id)
        refuseWrite = true
        XCTAssertFalse(store.toggleCompletion(for: id))
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).reminderIssues[id], .denied)
        refuseWrite = false
        XCTAssertTrue(store.toggleCompletion(for: id))
        XCTAssertNil(store.reminderNoticeID)
        XCTAssertTrue(TaskStore(storageURL: url, notifications: nil).reminderIssues.isEmpty)
    }

    func testSchedulingFailureDuringDragKeepsLastSavedOrderAndDisablingClearsIssue() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = TaskStore(storageURL: url, notifications: FailingScheduler())
        let enabled = ReminderSettings(isEnabled: true)
        XCTAssertTrue(store.add(title: "First", description: "", groupID: nil, reminder: ReminderSettings()))
        XCTAssertTrue(store.add(title: "Second", description: "", groupID: nil, reminder: enabled))
        let saved = store.tasks
        let second = try XCTUnwrap(saved.last)
        XCTAssertTrue(store.move(taskID: second.id, before: saved[0].id, persist: false))
        await store.waitForReminder(for: second.id)
        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertEqual(reopened.tasks, saved)
        XCTAssertEqual(reopened.reminderIssues[second.id], .denied)
        XCTAssertEqual(store.tasks.first?.id, second.id)
        store.cancelTaskOrderChanges()
        var disabled = enabled
        disabled.isEnabled = false
        XCTAssertTrue(store.update(taskID: second.id, title: second.title, description: "", groupID: nil, reminder: disabled))
        XCTAssertTrue(TaskStore(storageURL: url, notifications: nil).reminderIssues.isEmpty)
    }

    func testFailedIssueWriteCanBeRecoveredByRetryingSameFailure() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var writes = 0
        let store = TaskStore(storageURL: url, notifications: FailingScheduler(), write: { data, url in
            writes += 1
            if writes == 2 { throw CocoaError(.fileWriteOutOfSpace) }
            try data.write(to: url, options: .atomic)
        })
        XCTAssertTrue(store.add(title: "Send invoice", description: "", groupID: nil, reminder: ReminderSettings(isEnabled: true)))
        let id = try XCTUnwrap(store.tasks.first?.id)
        await store.waitForReminder(for: id)
        XCTAssertNotNil(store.errorMessage)
        XCTAssertEqual(store.reminderIssues[id], .denied)
        XCTAssertTrue(TaskStore(storageURL: url, notifications: nil).reminderIssues.isEmpty)
        store.retryReminder(for: id)
        await store.waitForReminder(for: id)
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).reminderIssues[id], .denied)
        store.retryReminder(for: id)
        await store.waitForReminder(for: id)
        XCTAssertNil(store.errorMessage)
        XCTAssertEqual(writes, 3)
        XCTAssertTrue(store.delete(taskID: id))
        XCTAssertTrue(TaskStore(storageURL: url, notifications: nil).reminderIssues.isEmpty)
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
