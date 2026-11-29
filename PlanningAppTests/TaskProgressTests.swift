import Combine
import XCTest
@testable import PlanningApp

@MainActor
final class TaskProgressTests: XCTestCase {
    private let todo = ProgressConfiguration.defaultMarkers[0]
    private let doing = ProgressConfiguration.defaultMarkers[1]

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("tasks.json")
    }

    private func enabledStore(_ tasks: [TaskItem], groups: [TaskGroup] = []) -> TaskStore {
        TaskStore(sampleData: PlanningData(tasks: tasks, groups: groups,
                                         progressConfiguration: ProgressConfiguration(isEnabled: true)))
    }

    func testDefaultsAreOffWithTwoStableEditableLabels() {
        let first = ProgressConfiguration()
        XCTAssertFalse(first.isEnabled)
        XCTAssertEqual(first.markers.map(\.label), ["To do", "In progress"])
        XCTAssertEqual(first, ProgressConfiguration())
        XCTAssertTrue(first.isValid)
    }

    func testLegacyVersionThreeLoadsOffAndEnablingPreservesTaskFields() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let group = TaskGroup(name: "Work")
        let original = TaskItem(title: "Existing", description: "Keep me", groupID: group.id,
                                reminder: ReminderSettings(hour: 12, minute: 15, weekday: 4))
        let data = PlanningData(tasks: [original], groups: [group])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(data)) as? [String: Any])
        object["version"] = 3
        object.removeValue(forKey: "progressConfiguration")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: object).write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil)
        XCTAssertFalse(store.hasLoadFailure)
        XCTAssertFalse(store.progressConfiguration.isEnabled)
        XCTAssertEqual(store.tasks, [original])
        XCTAssertTrue(store.setProgressEnabled(true))
        var expected = original
        expected.progressMarkerID = todo.id
        XCTAssertEqual(store.tasks, [expected])
        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertTrue(reopened.progressConfiguration.isEnabled)
        XCTAssertEqual(reopened.tasks, [expected])
        XCTAssertEqual(try JSONDecoder().decode(PlanningData.self, from: Data(contentsOf: url)).version, 4)
    }

    func testStableProgressOrderAppliesWithinEachGroupAndGeneral() {
        let group = TaskGroup(name: "Work")
        let first = TaskItem(title: "Doing first", groupID: group.id, progressMarkerID: doing.id)
        let second = TaskItem(title: "Todo first", groupID: group.id, progressMarkerID: todo.id)
        let third = TaskItem(title: "Doing second", groupID: group.id, progressMarkerID: doing.id)
        let fourth = TaskItem(title: "Todo second", groupID: group.id, progressMarkerID: todo.id)
        let generalDoing = TaskItem(title: "General doing", progressMarkerID: doing.id)
        let generalTodo = TaskItem(title: "General todo")
        let store = enabledStore([first, second, third, fourth, generalDoing, generalTodo], groups: [group])
        XCTAssertEqual(store.activeSections[0].tasks.map(\.id), [second.id, fourth.id, first.id, third.id])
        XCTAssertEqual(store.activeSections[1].tasks.map(\.id), [generalTodo.id, generalDoing.id])
        XCTAssertEqual(store.activeRows.compactMap { row -> UUID? in
            if case .task(let task, _, _) = row { return task.id }; return nil
        }, [second.id, fourth.id, first.id, third.id, generalTodo.id, generalDoing.id])
        XCTAssertEqual(store.tasks.map(\.id), [first.id, second.id, third.id, fourth.id, generalDoing.id, generalTodo.id])
    }

    func testMissingProgressAndGroupReferencesRemainVisibleInGeneral() {
        let missing = TaskItem(title: "Missing references", groupID: UUID(), progressMarkerID: UUID())
        let store = enabledStore([missing])
        XCTAssertEqual(store.progressMarker(for: missing), todo)
        XCTAssertEqual(store.activeSections.first?.title, "General")
        XCTAssertEqual(store.activeSections.first?.tasks.map(\.id), [missing.id])
    }

    func testTransferBeforeAnOrphanTaskUsesDisplayedGeneralMembership() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let work = TaskGroup(name: "Work")
        let source = TaskItem(title: "Source", groupID: work.id, progressMarkerID: todo.id)
        let orphan = TaskItem(title: "Missing group", groupID: UUID(), progressMarkerID: doing.id)
        let general = TaskItem(title: "General", progressMarkerID: doing.id)
        let data = PlanningData(tasks: [source, orphan, general], groups: [work],
                                progressConfiguration: ProgressConfiguration(isEnabled: true))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(data).write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil)
        XCTAssertFalse(store.hasLoadFailure)
        XCTAssertTrue(store.move(taskID: source.id, toGroup: nil, progressMarkerID: doing.id, before: orphan.id))
        let moved = try XCTUnwrap(store.tasks.first { $0.id == source.id })
        XCTAssertNil(moved.groupID)
        XCTAssertEqual(moved.progressMarkerID, doing.id)
        XCTAssertEqual(store.activeSections.last?.tasks.map(\.id), [source.id, orphan.id, general.id])
        XCTAssertEqual(store.tasks.first { $0.id == orphan.id }?.groupID, orphan.groupID)
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).tasks, store.tasks)
    }

    func testGeneralHeadingAppendIncludesOrphanTasksWithProgressOnOrOff() {
        for enabled in [false, true] {
            let work = TaskGroup(name: "Work")
            let general = TaskItem(title: "General", progressMarkerID: doing.id)
            let source = TaskItem(title: "Source", groupID: work.id, progressMarkerID: doing.id)
            let orphan = TaskItem(title: "Missing group", groupID: UUID(), progressMarkerID: doing.id)
            let store = TaskStore(sampleData: PlanningData(tasks: [general, source, orphan], groups: [work],
                                  progressConfiguration: ProgressConfiguration(isEnabled: enabled)))
            XCTAssertTrue(store.move(taskID: source.id, toGroup: nil))
            XCTAssertEqual(store.activeSections.last?.tasks.map(\.id), [general.id, orphan.id, source.id])
        }
    }

    func testMovingToLaneEndRetainsRawOrphanGroupAndStoredProgress() throws {
        let missingGroupID = UUID()
        let first = TaskItem(title: "First", groupID: missingGroupID, progressMarkerID: UUID())
        let second = TaskItem(title: "Second", groupID: missingGroupID, progressMarkerID: todo.id)
        let laterLabel = TaskItem(title: "Doing", groupID: missingGroupID, progressMarkerID: doing.id)
        let store = enabledStore([first, second, laterLabel])
        XCTAssertTrue(store.moveToEnd(taskID: first.id, persist: false))
        let reordered = try XCTUnwrap(store.activeTasks(in: missingGroupID).first { $0.id == first.id })
        XCTAssertEqual(reordered, first, "A live same-lane reorder must preserve the drag's raw lookup fields")
        XCTAssertEqual(store.activeTasks(in: missingGroupID, progressMarkerID: todo.id).map(\.id), [second.id, first.id])
        XCTAssertEqual(store.activeTasks(in: missingGroupID, progressMarkerID: doing.id).map(\.id), [laterLabel.id])
        store.cancelTaskOrderChanges()
        XCTAssertEqual(store.tasks, [first, second, laterLabel])
    }

    func testLastTaskInProgressLaneDoesNotJumpIntoAnotherLabel() {
        let missingGroupID = UUID()
        let first = TaskItem(title: "To do", groupID: missingGroupID, progressMarkerID: todo.id)
        let laterLabel = TaskItem(title: "Doing", groupID: missingGroupID, progressMarkerID: doing.id)
        let store = enabledStore([first, laterLabel])
        XCTAssertFalse(store.moveToEnd(taskID: first.id))
        XCTAssertEqual(store.tasks, [first, laterLabel])
    }

    func testDisplayedGeneralLanesStayFreshAcrossMovesConfigurationReloadAndPurge() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let work = TaskGroup(name: "Work")
        let missingGroup = TaskGroup(name: "Recovered")
        let orphan = TaskItem(title: "Missing group", groupID: missingGroup.id, progressMarkerID: todo.id)
        let general = TaskItem(title: "General", progressMarkerID: doing.id)
        let source = TaskItem(title: "Work", groupID: work.id, progressMarkerID: doing.id)
        let data = PlanningData(tasks: [orphan, general, source], groups: [work],
                                progressConfiguration: ProgressConfiguration(isEnabled: true))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(data).write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil)
        XCTAssertNil(store.displayGroupID(for: orphan))
        XCTAssertEqual(store.displayGroupID(for: source), work.id)
        XCTAssertEqual(store.displayedActiveTasks(in: nil).map(\.id), [orphan.id, general.id])
        XCTAssertEqual(store.displayedActiveTasks(in: nil, progressMarkerID: doing.id).map(\.id), [general.id])
        XCTAssertEqual(store.activeTasks(in: nil).map(\.id), [general.id])
        XCTAssertEqual(store.activeTasks(in: missingGroup.id).map(\.id), [orphan.id])
        XCTAssertTrue(store.displayedActiveTasks(in: missingGroup.id).isEmpty)
        XCTAssertTrue(store.move(taskID: source.id, toGroup: nil, progressMarkerID: doing.id, before: general.id))
        XCTAssertEqual(store.displayedActiveTasks(in: nil).map(\.id), [orphan.id, source.id, general.id])
        XCTAssertTrue(store.updateProgressConfiguration(ProgressConfiguration(isEnabled: true, markers: [doing, todo])))
        XCTAssertEqual(store.displayedActiveTasks(in: nil).map(\.id), [source.id, general.id, orphan.id])
        store.releasePresentationCaches()
        XCTAssertEqual(store.displayedActiveTasks(in: nil, progressMarkerID: doing.id).map(\.id), [source.id, general.id])

        let recovered = PlanningData(tasks: store.tasks, groups: [work, missingGroup], progressConfiguration: store.progressConfiguration)
        try JSONEncoder().encode(recovered).write(to: url, options: .atomic)
        store.reload()
        XCTAssertEqual(store.displayGroupID(for: orphan), missingGroup.id)
        XCTAssertEqual(store.displayedActiveTasks(in: nil).map(\.id), [source.id, general.id])
        XCTAssertEqual(store.displayedActiveTasks(in: missingGroup.id).map(\.id), [orphan.id])
    }

    func testCancellingLiveReorderRestoresSavedStateWithoutWriting() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let first = TaskItem(title: "First", progressMarkerID: todo.id)
        let second = TaskItem(title: "Second", progressMarkerID: todo.id)
        let data = PlanningData(tasks: [first, second], groups: [], progressConfiguration: ProgressConfiguration(isEnabled: true))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = try JSONEncoder().encode(data)
        try bytes.write(to: url)
        var writes = 0
        let store = TaskStore(storageURL: url, notifications: nil, write: { _, _ in writes += 1 })
        XCTAssertTrue(store.move(taskID: second.id, before: first.id, persist: false))
        XCTAssertEqual(store.displayedActiveTasks(in: nil).map(\.id), [second.id, first.id])
        store.cancelTaskOrderChanges()
        XCTAssertEqual(store.tasks, data.tasks)
        XCTAssertEqual(store.displayedActiveTasks(in: nil).map(\.id), [first.id, second.id])
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        XCTAssertEqual(writes, 0)
        let revision = store.taskRevision
        store.cancelTaskOrderChanges()
        XCTAssertEqual(store.taskRevision, revision)
    }

    func testCancellingLaterPreviewPreservesLatestSavedEdits() {
        let first = TaskItem(title: "First")
        let second = TaskItem(title: "Second")
        let store = enabledStore([first, second])
        XCTAssertTrue(store.move(taskID: second.id, before: first.id, persist: false))
        XCTAssertTrue(store.update(taskID: first.id, title: "Saved edit", description: "", groupID: nil, reminder: first.reminder))
        let saved = store.tasks
        XCTAssertTrue(store.move(taskID: first.id, before: second.id, persist: false))
        store.cancelTaskOrderChanges()
        XCTAssertEqual(store.tasks, saved)
        XCTAssertEqual(store.tasks.last?.title, "Saved edit")
    }

    func testChangingProgressRefreshesWarmCollectionsAndPersistsWithoutCompleting() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = TaskStore(storageURL: url, notifications: nil)
        XCTAssertTrue(store.add(title: "First", description: "", groupID: nil, reminder: ReminderSettings()))
        XCTAssertTrue(store.add(title: "Second", description: "", groupID: nil, reminder: ReminderSettings()))
        XCTAssertTrue(store.setProgressEnabled(true))
        let first = store.tasks[0]
        let second = store.tasks[1]
        _ = store.activeSections
        _ = store.activeTasks(in: nil, progressMarkerID: todo.id)
        XCTAssertTrue(store.setProgress(taskID: first.id, markerID: doing.id))
        XCTAssertEqual(store.activeSections.first?.tasks.map(\.id), [second.id, first.id])
        XCTAssertEqual(store.activeTasks(in: nil, progressMarkerID: todo.id).map(\.id), [second.id])
        XCTAssertEqual(store.activeTasks(in: nil, progressMarkerID: doing.id).map(\.id), [first.id])
        XCTAssertFalse(store.tasks[0].isCompleted)
        XCTAssertEqual(store.tasks[0].reminder, first.reminder)
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).tasks[0].progressMarkerID, doing.id)
    }

    func testDisablingRetainsAssignmentsAndRestoresManualOrder() {
        let first = TaskItem(title: "First", progressMarkerID: doing.id)
        let second = TaskItem(title: "Second", progressMarkerID: todo.id)
        let store = enabledStore([first, second])
        XCTAssertEqual(store.activeSections[0].tasks.map(\.id), [second.id, first.id])
        XCTAssertTrue(store.setProgressEnabled(false))
        XCTAssertEqual(store.activeSections[0].tasks.map(\.id), [first.id, second.id])
        XCTAssertEqual(store.tasks[0].progressMarkerID, doing.id)
        XCTAssertFalse(store.setProgress(taskID: first.id, markerID: todo.id))
        XCTAssertTrue(store.setProgressEnabled(true))
        XCTAssertEqual(store.activeSections[0].tasks.map(\.id), [second.id, first.id])
    }

    func testRenamingAndReorderingLabelsKeepExistingAssignments() {
        let first = TaskItem(title: "Legacy unassigned")
        let second = TaskItem(title: "Doing", progressMarkerID: doing.id)
        let store = enabledStore([first, second])
        _ = store.activeSections
        _ = store.progressMarker(for: first)
        var renamed = doing
        renamed.label = "Working"
        let config = ProgressConfiguration(isEnabled: true, markers: [renamed, todo])
        XCTAssertTrue(store.updateProgressConfiguration(config))
        XCTAssertEqual(store.activeSections[0].tasks.map(\.id), [second.id, first.id])
        XCTAssertEqual(store.tasks[0].progressMarkerID, todo.id)
        XCTAssertEqual(store.progressMarker(for: store.tasks[1]).label, "Working")
        XCTAssertTrue(store.add(title: "New task", description: "", groupID: nil, reminder: ReminderSettings()))
        XCTAssertEqual(store.tasks.first(where: { $0.title == "New task" })?.progressMarkerID, doing.id)
    }

    func testBothDefaultsCanBeRemovedAndUsedLabelsMapToFirstRemainingOnSave() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let archived = TaskItem(title: "Archived", isCompleted: true, archivedAt: Date(timeIntervalSince1970: 100), progressMarkerID: doing.id)
        let original = PlanningData(tasks: [TaskItem(title: "Todo"), archived], groups: [])
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(original).write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil)
        let custom = ProgressMarker(label: "Draft")
        let config = ProgressConfiguration(isEnabled: true, markers: [custom])
        XCTAssertTrue(store.updateProgressConfiguration(config))
        XCTAssertEqual(store.tasks.map(\.progressMarkerID), [custom.id, custom.id])
        XCTAssertTrue(store.tasks[1].isArchived)
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).progressConfiguration, config)
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).tasks, store.tasks)
    }

    func testInvalidConfigurationsAndUnknownSelectionDoNotWrite() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var writes = 0
        let store = TaskStore(storageURL: url, notifications: nil, write: { data, url in
            writes += 1
            try data.write(to: url, options: .atomic)
        })
        XCTAssertTrue(store.add(title: "Task", description: "", groupID: nil, reminder: ReminderSettings()))
        XCTAssertTrue(store.setProgressEnabled(true))
        let before = writes
        for markers in [[], [todo, todo], [todo, ProgressMarker(label: "to DO")], [ProgressMarker(label: " ")]] {
            XCTAssertFalse(store.updateProgressConfiguration(ProgressConfiguration(isEnabled: true, markers: markers)))
        }
        XCTAssertFalse(store.setProgress(taskID: store.tasks[0].id, markerID: UUID()))
        XCTAssertEqual(writes, before)
        XCTAssertEqual(store.progressConfiguration.markers, [todo, doing])
    }

    func testFailedConfigurationAndProgressWritesRetainStateAndBytes() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var fail = false
        let store = TaskStore(storageURL: url, notifications: nil, write: { data, url in
            if fail { throw CocoaError(.fileWriteNoPermission) }
            try data.write(to: url, options: .atomic)
        })
        XCTAssertTrue(store.add(title: "Task", description: "", groupID: nil, reminder: ReminderSettings()))
        let original = store.tasks
        let bytes = try Data(contentsOf: url)
        fail = true
        XCTAssertFalse(store.setProgressEnabled(true))
        XCTAssertFalse(store.progressConfiguration.isEnabled)
        XCTAssertEqual(store.tasks, original)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
        fail = false
        XCTAssertTrue(store.setProgressEnabled(true))
        let saved = store.tasks
        let enabledBytes = try Data(contentsOf: url)
        fail = true
        XCTAssertFalse(store.setProgress(taskID: saved[0].id, markerID: doing.id))
        XCTAssertEqual(store.tasks, saved)
        XCTAssertEqual(try Data(contentsOf: url), enabledBytes)
    }

    func testDraggingAcrossProgressChangesLabelButNeverCrossesGroups() {
        let first = TaskItem(title: "First", progressMarkerID: todo.id)
        let doingTask = TaskItem(title: "Doing", progressMarkerID: doing.id)
        let second = TaskItem(title: "Second", progressMarkerID: todo.id)
        let group = TaskGroup(name: "Other")
        let other = TaskItem(title: "Other group", groupID: group.id, progressMarkerID: todo.id)
        let store = enabledStore([first, doingTask, second, other], groups: [group])
        XCTAssertFalse(store.move(taskID: first.id, before: other.id))
        XCTAssertTrue(store.move(taskID: first.id, before: doingTask.id))
        XCTAssertEqual(store.tasks.first(where: { $0.id == first.id })?.progressMarkerID, doing.id)
        XCTAssertTrue(store.moveToEnd(taskID: first.id))
        XCTAssertEqual(store.activeTasks(in: nil).map(\.id), [second.id, doingTask.id, first.id])
        XCTAssertEqual(store.activeSections[0].tasks.map(\.id), [other.id])
        XCTAssertTrue(store.tasks.allSatisfy { !$0.isCompleted })
    }

    func testDroppingIntoAnEmptyProgressSectionAssignsItAndRetainsGroup() {
        let group = TaskGroup(name: "Work")
        let task = TaskItem(title: "Plan", groupID: group.id, progressMarkerID: todo.id)
        let store = enabledStore([task], groups: [group])
        XCTAssertTrue(store.activeSections[0].progressSections[1].tasks.isEmpty)
        XCTAssertTrue(store.move(taskID: task.id, toProgressMarker: doing.id))
        XCTAssertEqual(store.tasks[0].groupID, group.id)
        XCTAssertEqual(store.tasks[0].progressMarkerID, doing.id)
        XCTAssertEqual(store.activeSections[0].progressSections[1].tasks.map(\.id), [task.id])
        XCTAssertFalse(store.tasks[0].isCompleted)
        XCTAssertFalse(store.move(taskID: task.id, toProgressMarker: doing.id))
    }

    func testFailedReorderRollsBackWarmProgressLanesAndKeepsConfiguration() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let first = TaskItem(title: "First", progressMarkerID: todo.id)
        let second = TaskItem(title: "Second", progressMarkerID: todo.id)
        let snapshot = PlanningData(tasks: [first, second], groups: [], progressConfiguration: ProgressConfiguration(isEnabled: true))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil, write: { _, _ in throw CocoaError(.fileWriteNoPermission) })
        XCTAssertTrue(store.move(taskID: first.id, toProgressMarker: doing.id, persist: false))
        _ = store.activeTasks(in: nil, progressMarkerID: todo.id)
        XCTAssertFalse(store.persistTaskOrder())
        XCTAssertEqual(store.activeTasks(in: nil, progressMarkerID: todo.id).map(\.id), [first.id, second.id])
        XCTAssertEqual(store.progressConfiguration, snapshot.progressConfiguration)
    }

    func testCompletionArchiveRestoreKeepProgressAndCopyStartsFresh() throws {
        let original = TaskItem(title: "Original", progressMarkerID: doing.id)
        let store = enabledStore([original])
        XCTAssertTrue(store.toggleCompletion(for: original.id))
        XCTAssertTrue(store.archive(taskID: original.id))
        XCTAssertTrue(store.restore(taskID: original.id))
        XCTAssertEqual(store.completedTasks[0].progressMarkerID, doing.id)
        let draft = store.completedTasks[0].newTaskDraft(in: [])
        XCTAssertNil(draft.progressMarkerID)
        XCTAssertFalse(draft.isCompleted)
        XCTAssertTrue(store.toggleCompletion(for: original.id))
        XCTAssertEqual(store.progressMarker(for: store.incompleteTasks[0]), doing)
        XCTAssertFalse(store.setProgress(taskID: UUID(), markerID: todo.id))
    }

    func testExplicitGroupMovePersistsProgressFieldsAndStableRowIdentity() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let work = TaskGroup(name: "Work")
        let personal = TaskGroup(name: "Personal")
        let source = TaskItem(title: "Keep my details", description: "Notes", groupID: work.id, progressMarkerID: todo.id)
        let target = TaskItem(title: "Target", groupID: personal.id, progressMarkerID: doing.id)
        let snapshot = PlanningData(tasks: [source, target], groups: [work, personal], progressConfiguration: ProgressConfiguration(isEnabled: true))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil)
        let beforeIDs = Set(store.activeRows.compactMap { row -> UUID? in
            if case .task(let task, _, _) = row { return task.id }; return nil
        })
        XCTAssertTrue(store.move(taskID: source.id, toGroup: personal.id, progressMarkerID: doing.id, before: target.id))
        let moved = try XCTUnwrap(store.tasks.first(where: { $0.id == source.id }))
        XCTAssertEqual(moved.groupID, personal.id)
        XCTAssertEqual(moved.progressMarkerID, doing.id)
        XCTAssertEqual(moved.title, source.title)
        XCTAssertEqual(moved.description, source.description)
        XCTAssertEqual(moved.reminder, source.reminder)
        XCTAssertFalse(moved.isCompleted)
        XCTAssertEqual(Set(store.activeRows.compactMap { row -> UUID? in
            if case .task(let task, _, _) = row { return task.id }; return nil
        }), beforeIDs)
        XCTAssertEqual(Set(store.activeRows.map(\.id)).count, store.activeRows.count)
        XCTAssertEqual(TaskStore(storageURL: url, notifications: nil).tasks, store.tasks)
    }

    func testGroupHeadingMoveRetainsProgressAndGeneralCanReceiveTasks() {
        let work = TaskGroup(name: "Work")
        let personal = TaskGroup(name: "Personal")
        let task = TaskItem(title: "Doing", groupID: work.id, progressMarkerID: doing.id)
        let store = enabledStore([task], groups: [work, personal])
        XCTAssertTrue(store.activeRows.contains { if case .group(let group, true) = $0 { return group?.id == personal.id }; return false })
        XCTAssertTrue(store.move(taskID: task.id, toGroup: personal.id))
        XCTAssertEqual(store.tasks[0].progressMarkerID, doing.id)
        XCTAssertTrue(store.move(taskID: task.id, toGroup: nil))
        XCTAssertNil(store.tasks[0].groupID)
        XCTAssertEqual(store.progressMarker(for: store.tasks[0]), doing)
        XCTAssertFalse(store.move(taskID: task.id, toGroup: UUID()))
    }

    func testFailedCrossGroupDropRestoresGroupProgressAndPresentation() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let work = TaskGroup(name: "Work")
        let personal = TaskGroup(name: "Personal")
        let task = TaskItem(title: "Original", groupID: work.id, progressMarkerID: todo.id)
        let data = PlanningData(tasks: [task], groups: [work, personal], progressConfiguration: ProgressConfiguration(isEnabled: true))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let bytes = try JSONEncoder().encode(data)
        try bytes.write(to: url)
        let store = TaskStore(storageURL: url, notifications: nil, write: { _, _ in throw CocoaError(.fileWriteNoPermission) })
        _ = store.activeRows
        XCTAssertTrue(store.move(taskID: task.id, toGroup: personal.id, progressMarkerID: doing.id, persist: false))
        _ = store.activeRows
        XCTAssertFalse(store.persistTaskOrder())
        XCTAssertEqual(store.tasks, [task])
        XCTAssertEqual(store.activeSections.first?.tasks.map(\.id), [task.id])
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testGroupMoveWhileProgressIsOffPreservesTheSavedMarker() {
        let work = TaskGroup(name: "Work")
        let task = TaskItem(title: "Work", groupID: work.id, progressMarkerID: doing.id)
        let store = TaskStore(sampleData: PlanningData(tasks: [task], groups: [work]))
        XCTAssertTrue(store.move(taskID: task.id, toGroup: nil))
        XCTAssertNil(store.tasks[0].groupID)
        XCTAssertEqual(store.tasks[0].progressMarkerID, doing.id)
        XCTAssertFalse(store.progressConfiguration.isEnabled)
        store.releasePresentationCaches()
        XCTAssertEqual(store.activeRows.filter { if case .task = $0 { return true }; return false }.count, 1)
    }

    func testCorruptProgressSnapshotsAreProtected() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        for markers in [[], [todo, todo]] {
            let snapshot = PlanningData(tasks: [], groups: [], progressConfiguration: ProgressConfiguration(isEnabled: true, markers: markers))
            let bytes = try JSONEncoder().encode(snapshot)
            try bytes.write(to: url)
            let store = TaskStore(storageURL: url, notifications: nil)
            XCTAssertTrue(store.hasLoadFailure)
            XCTAssertFalse(store.setProgressEnabled(true))
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }

    func testMoveCommandsStayWithinTheDisplayedProgressLane() {
        let a = TaskItem(title: "A", progressMarkerID: doing.id)
        let b = TaskItem(title: "B", progressMarkerID: doing.id)
        let c = TaskItem(title: "C", progressMarkerID: todo.id)
        let store = enabledStore([a, c, b])
        store.moveOnePosition(a, down: true)
        XCTAssertEqual(store.displayedActiveTasks(in: nil, progressMarkerID: doing.id).map(\.id), [b.id, a.id])
        XCTAssertEqual(store.tasks, [b, c, a])
        store.moveOnePosition(a, down: false)
        XCTAssertEqual(store.displayedActiveTasks(in: nil, progressMarkerID: doing.id).map(\.id), [a.id, b.id])
        XCTAssertEqual(store.progressMarker(for: b).id, doing.id)
    }

    func testMovingInGeneralPreservesMissingGroupAndStageReferences() {
        let older = TaskItem(title: "Older task", groupID: UUID(), progressMarkerID: UUID())
        let next = TaskItem(title: "Next task", progressMarkerID: todo.id)
        let store = enabledStore([older, next])
        store.moveOnePosition(older, down: true)
        XCTAssertEqual(store.tasks, [next, older])
    }

    func testCachePurgeDoesNotPublishOrChangeAssignments() {
        let task = TaskItem(title: "Doing", progressMarkerID: doing.id)
        let store = enabledStore([task])
        _ = store.activeSections
        _ = store.activeTasks(in: nil, progressMarkerID: doing.id)
        _ = store.progressMarker(for: task)
        var events = 0
        let subscription = store.objectWillChange.sink { events += 1 }
        let revision = store.taskRevision
        store.releasePresentationCaches()
        XCTAssertEqual(events, 0)
        XCTAssertEqual(store.taskRevision, revision)
        XCTAssertEqual(store.activeTasks(in: nil, progressMarkerID: doing.id).map(\.id), [task.id])
        XCTAssertEqual(store.progressMarker(for: task), doing)
        withExtendedLifetime(subscription) {}
    }

    func testProgressChangeDoesNotInvalidatePendingReminderScheduling() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let scheduler = ProgressReminderSpy()
        let store = TaskStore(storageURL: url, notifications: scheduler)
        XCTAssertTrue(store.setProgressEnabled(true))
        var reminder = ReminderSettings()
        reminder.isEnabled = true
        XCTAssertTrue(store.add(title: "Reminder", description: "", groupID: nil, reminder: reminder))
        let id = store.tasks[0].id
        // Change metadata before the queued reminder operation begins.
        XCTAssertTrue(store.setProgress(taskID: id, markerID: doing.id))
        for _ in 0..<20 where scheduler.scheduled.isEmpty { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled, [id])
        XCTAssertTrue(scheduler.cancelled.isEmpty)
    }

    func testDetailMetadataSavesDoNotRescheduleRemindersButScheduleChangesDo() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let scheduler = ProgressReminderSpy()
        let store = TaskStore(storageURL: url, notifications: scheduler)
        XCTAssertTrue(store.setProgressEnabled(true))
        let group = try XCTUnwrap(store.createGroup(named: "Work"))
        var reminder = ReminderSettings(isEnabled: true, hour: 9, minute: 30, repeatsUntilCompleted: false)
        XCTAssertTrue(store.add(title: "Reminder", description: "", groupID: nil, reminder: reminder))
        let id = store.tasks[0].id
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled, [id])

        XCTAssertTrue(store.update(taskID: id, title: "Reminder", description: "", groupID: nil,
                                   reminder: reminder, progressMarkerID: doing.id))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled, [id], "A progress-only save must not recreate a delivered one-shot reminder")
        XCTAssertTrue(store.update(taskID: id, title: "Reminder", description: "Notes", groupID: group.id,
                                   reminder: reminder, progressMarkerID: doing.id))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled, [id])

        XCTAssertTrue(store.update(taskID: id, title: "Renamed", description: "Notes", groupID: group.id,
                                   reminder: reminder, progressMarkerID: doing.id))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled.count, 2)
        reminder.hour = 10
        XCTAssertTrue(store.update(taskID: id, title: "Renamed", description: "Notes", groupID: group.id,
                                   reminder: reminder, progressMarkerID: doing.id))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled.count, 3)
        reminder.isEnabled = false
        XCTAssertTrue(store.update(taskID: id, title: "Renamed", description: "Notes", groupID: group.id,
                                   reminder: reminder, progressMarkerID: doing.id))
        XCTAssertEqual(scheduler.cancelled, [id])
    }

    func testMetadataEditBeforeQueuedReminderStartsStillSchedulesOnce() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let scheduler = ProgressReminderSpy()
        let store = TaskStore(storageURL: url, notifications: scheduler)
        XCTAssertTrue(store.setProgressEnabled(true))
        let reminder = ReminderSettings(isEnabled: true)
        XCTAssertTrue(store.add(title: "Reminder", description: "", groupID: nil, reminder: reminder))
        let id = store.tasks[0].id
        XCTAssertTrue(store.update(taskID: id, title: "Reminder", description: "New notes", groupID: nil,
                                   reminder: reminder, progressMarkerID: doing.id))
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(scheduler.scheduled, [id])
        XCTAssertTrue(scheduler.cancelled.isEmpty)
    }
}

@MainActor
private final class ProgressReminderSpy: TaskNotificationScheduling {
    var scheduled: [UUID] = []
    var cancelled: [UUID] = []
    func schedule(for task: TaskItem) async { scheduled.append(task.id) }
    func cancel(for taskID: UUID) { cancelled.append(taskID) }
}

extension TaskProgressTests {
    func testPlansHaveIndependentWorkflows() throws {
        var first = TaskPlan(title: "Publish a case study")
        let second = TaskPlan(title: "Prepare a demo")
        first.workflow.markers[1].label = "In review"

        XCTAssertNotEqual(first.id, second.id)
        XCTAssertTrue(first.workflow.isEnabled)
        XCTAssertTrue(first.workflow.isValid)
        XCTAssertEqual(second.workflow.markers.map(\.label), ["To do", "In progress"])
        let data = try JSONEncoder().encode(first)
        XCTAssertEqual(try JSONDecoder().decode(TaskPlan.self, from: data), first)
    }

    func testTaskRoundTripsPlanMembershipAndDueDate() throws {
        let plan = TaskPlan(title: "Publish a case study")
        let instant = Date(timeIntervalSince1970: 0)
        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: -18_000))
        let dueDate = TaskDueDate(instant, timeZone: timeZone)
        let task = TaskItem(title: "Review the draft", planID: plan.id, dueDate: dueDate)
        let encoded = try JSONEncoder().encode(task)

        XCTAssertEqual(dueDate.year, 1969)
        XCTAssertEqual(dueDate.month, 12)
        XCTAssertEqual(dueDate.day, 31)
        XCTAssertFalse(task.reminder.isEnabled)
        XCTAssertEqual(try JSONDecoder().decode(TaskItem.self, from: encoded), task)
    }

    func testLegacyTaskWithAGroupDecodesWithoutPlanOrDueDate() throws {
        let task = TaskItem(title: "Existing task", groupID: UUID(), progressMarkerID: todo.id)
        let data = try JSONEncoder().encode(task)
        let fields = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(fields["planID"])
        XCTAssertNil(fields["dueDate"])
        XCTAssertEqual(try JSONDecoder().decode(TaskItem.self, from: data), task)
    }
}

extension TaskProgressTests {
    func testLegacyPlanDecodesWithAnEmptyDescription() throws {
        let plan = TaskPlan(title: "Launch")
        let encoded = try JSONEncoder().encode(plan)
        var fields = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        fields.removeValue(forKey: "description")
        let legacy = try JSONSerialization.data(withJSONObject: fields)
        XCTAssertEqual(try JSONDecoder().decode(TaskPlan.self, from: legacy), plan)
    }

    func testPlanDetailsAndDisabledWorkflowSurviveReload() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = TaskStore(storageURL: url, notifications: nil)
        let plan = try XCTUnwrap(store.createPlan(title: "Launch", description: "Begin"))
        XCTAssertTrue(store.add(title: "Draft", description: "", groupID: nil, reminder: ReminderSettings(),
                                progressMarkerID: doing.id, planID: plan.id))
        var workflow = plan.workflow
        workflow.isEnabled = false
        XCTAssertTrue(store.updatePlan(id: plan.id, title: "  Ship  ", description: "  First line\nSecond line  ", workflow: workflow))
        let reopened = TaskStore(storageURL: url, notifications: nil)
        let saved = try XCTUnwrap(reopened.plan(for: plan.id))
        XCTAssertEqual(saved.title, "Ship")
        XCTAssertEqual(saved.description, "First line\nSecond line")
        XCTAssertEqual(saved.workflow, workflow)
        XCTAssertEqual(reopened.activePlanSections(for: saved).first?.tasks.map(\.title), ["Draft"])
        XCTAssertEqual(reopened.planTasks(for: saved.id).first?.progressMarkerID, doing.id)
    }

    func testProgressBarUsesThePlansStageOrderAndCompletion() throws {
        let pitch = ProgressMarker(label: "Pitch")
        let draft = ProgressMarker(label: "Draft")
        let publish = ProgressMarker(label: "Publish")
        let plan = TaskPlan(title: "Article", workflow: ProgressConfiguration(isEnabled: true, markers: [pitch, draft, publish]))
        var member = TaskItem(title: "Article draft", progressMarkerID: publish.id, planID: plan.id)
        var data = PlanningData(tasks: [member], groups: [])
        data.plans = [plan]
        let store = TaskStore(sampleData: data)

        XCTAssertEqual(store.progressPresentation(for: member).label, "Publish")
        XCTAssertEqual(store.progressPresentation(for: member).fraction, 2.0 / 3.0, accuracy: 0.001)
        let standalone = TaskItem(title: "Errand", progressMarkerID: doing.id)
        XCTAssertEqual(store.progressPresentation(for: standalone).label, "In progress")
        XCTAssertEqual(store.progressPresentation(for: standalone).fraction, 0.5)
        var workflow = plan.workflow
        workflow.markers = [publish, pitch, draft]
        XCTAssertTrue(store.updatePlanWorkflow(planID: plan.id, workflow: workflow))
        XCTAssertEqual(store.progressPresentation(for: member).fraction, 0)
        store.releasePresentationCaches()
        member.progressMarkerID = UUID()
        XCTAssertEqual(store.progressPresentation(for: member).label, "Publish")
        XCTAssertEqual(store.progressPresentation(for: member).fraction, 0)
        member.isCompleted = true
        XCTAssertEqual(store.progressPresentation(for: member).label, "Completed")
        XCTAssertEqual(store.progressPresentation(for: member).fraction, 1)
    }

    func testPlansKeepMembershipWorkflowAndProgressAcrossReload() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = TaskStore(storageURL: url, notifications: nil)
        let first = try XCTUnwrap(store.createPlan(title: "  Launch  "))
        let second = try XCTUnwrap(store.createPlan(title: "Review"))
        var workflow = first.workflow
        let waiting = ProgressMarker(label: "Waiting")
        workflow.markers.append(waiting)
        XCTAssertTrue(store.updatePlanWorkflow(planID: first.id, workflow: workflow))
        XCTAssertTrue(store.add(title: "Review draft", description: "", groupID: nil,
                                reminder: ReminderSettings(), progressMarkerID: waiting.id, planID: first.id))
        XCTAssertFalse(store.add(title: "Wrong stage", description: "", groupID: nil,
                                 reminder: ReminderSettings(), progressMarkerID: waiting.id, planID: second.id))
        XCTAssertTrue(store.add(title: "Buy coffee", description: "", groupID: nil, reminder: ReminderSettings()))
        let member = try XCTUnwrap(store.planTasks(for: first.id).first)
        XCTAssertEqual(store.standaloneTasks.map(\.title), ["Buy coffee"])
        XCTAssertEqual(store.activePlanSections(for: try XCTUnwrap(store.plan(for: first.id))).last?.tasks, [member])
        XCTAssertTrue(store.toggleCompletion(for: member.id))
        XCTAssertEqual(store.planProgress(for: first.id).completed, 1)

        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertFalse(reopened.hasLoadFailure)
        XCTAssertEqual(reopened.plans.map(\.title), ["Launch", "Review"])
        XCTAssertEqual(reopened.planProgress(for: first.id).total, 1)
        XCTAssertEqual(reopened.planProgress(for: first.id).completed, 1)
        XCTAssertEqual(reopened.completedPlanTasks(for: first.id).map(\.id), [member.id])
        XCTAssertEqual(reopened.plan(for: first.id)?.workflow, workflow)
        XCTAssertEqual(reopened.plan(for: second.id)?.workflow, second.workflow)
        reopened.releasePresentationCaches()
        XCTAssertEqual(reopened.planProgress(for: first.id).completed, 1)
    }

    func testPlanStageRemovalIsAtomicAndScopedToItsMembers() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var refuseWrite = false
        let store = TaskStore(storageURL: url, notifications: nil, write: { data, url in
            if refuseWrite { throw CocoaError(.fileWriteOutOfSpace) }
            try data.write(to: url, options: .atomic)
        })
        let plan = try XCTUnwrap(store.createPlan(title: "Publish"))
        let other = try XCTUnwrap(store.createPlan(title: "Review"))
        let removed = plan.workflow.markers[1].id
        for owner in [plan, other] {
            XCTAssertTrue(store.add(title: owner.title, description: "", groupID: nil, reminder: ReminderSettings(),
                                    progressMarkerID: removed, planID: owner.id))
        }
        let member = try XCTUnwrap(store.activePlanSections(for: plan).last?.tasks.first)
        let originalTasks = store.tasks
        let originalBytes = try Data(contentsOf: url)
        var edited = plan.workflow
        edited.markers.removeLast()
        refuseWrite = true
        XCTAssertNil(store.createPlan(title: "Failed plan"))
        XCTAssertFalse(store.updatePlanWorkflow(planID: plan.id, workflow: edited))
        XCTAssertEqual(store.plans, [plan, other])
        XCTAssertEqual(store.tasks, originalTasks)
        XCTAssertEqual(store.activePlanSections(for: plan).last?.tasks, [member])
        XCTAssertEqual(try Data(contentsOf: url), originalBytes)
        refuseWrite = false
        XCTAssertTrue(store.updatePlanWorkflow(planID: plan.id, workflow: edited))
        XCTAssertEqual(store.activePlanSections(for: plan).map(\.marker), edited.markers)
        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertEqual(reopened.plan(for: plan.id)?.workflow, edited)
        XCTAssertEqual(reopened.planTasks(for: plan.id).first?.progressMarkerID, edited.markers[0].id)
        XCTAssertEqual(reopened.planTasks(for: other.id).first?.progressMarkerID, removed)
    }

    func testReopeningLastCompletedMemberRefreshesCachedPlanSections() throws {
        let plan = TaskPlan(title: "Publish")
        let member = TaskItem(title: "Draft", planID: plan.id)
        var data = PlanningData(tasks: [member], groups: [])
        data.plans = [plan]
        let store = TaskStore(sampleData: data)
        XCTAssertEqual(store.activePlanSections(for: plan).first?.tasks, [member])
        XCTAssertTrue(store.toggleCompletion(for: member.id))
        for _ in 0..<3 {
            XCTAssertTrue(store.activePlanSections(for: plan).allSatisfy { $0.rows.isEmpty })
        }
        store.releasePresentationCaches()
        XCTAssertTrue(store.activePlanSections(for: plan).allSatisfy { $0.rows.isEmpty })
        XCTAssertTrue(store.toggleCompletion(for: member.id))
        XCTAssertEqual(store.activePlanSections(for: plan).first?.tasks, [member])
    }

    func testTransferUsesMatchingStageByNameAndStartsUnadvancedTasksAtTheBeginning() throws {
        let first = ProgressMarker(label: "Draft")
        let review = ProgressMarker(label: "IN PROGRESS")
        let plan = TaskPlan(title: "Publish", workflow: ProgressConfiguration(isEnabled: true, markers: [first, review]))
        let started = TaskItem(title: "Started", progressMarkerID: doing.id)
        let waiting = TaskItem(title: "Waiting", progressMarkerID: todo.id)
        var data = PlanningData(tasks: [started, waiting], groups: [], progressConfiguration: ProgressConfiguration(isEnabled: true))
        data.plans = [plan]
        let store = TaskStore(sampleData: data)
        let match = try XCTUnwrap(store.planTransfer(for: started.id, to: plan.id))
        let start = try XCTUnwrap(store.planTransfer(for: waiting.id, to: plan.id))
        XCTAssertNil(match.stageOption)
        XCTAssertNil(start.stageOption)
        XCTAssertTrue(store.moveTask(toPlan: match))
        XCTAssertTrue(store.moveTask(toPlan: start))
        XCTAssertEqual(store.planTasks(for: plan.id).map(\.progressMarkerID), [review.id, first.id])
        XCTAssertTrue(store.standaloneTasks.isEmpty)
        XCTAssertNil(store.planTransfer(for: started.id, to: plan.id))
    }

    func testUnmatchedStageChoiceCommitsMembershipAndWorkflowTogether() throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var refuseWrite = false
        let store = TaskStore(storageURL: url, notifications: nil, write: { data, url in
            if refuseWrite { throw CocoaError(.fileWriteOutOfSpace) }
            try data.write(to: url, options: .atomic)
        })
        XCTAssertTrue(store.setProgressEnabled(true))
        let group = try XCTUnwrap(store.createGroup(named: "Work"))
        let plan = try XCTUnwrap(store.createPlan(title: "Publish", workflow: ProgressConfiguration(markers: [ProgressMarker(label: "Draft")])))
        var reminder = ReminderSettings()
        reminder.isEnabled = true
        XCTAssertTrue(store.add(title: "Review", description: "Notes", groupID: group.id, reminder: reminder, progressMarkerID: doing.id))
        let original = try XCTUnwrap(store.standaloneTasks.first)
        let originalBytes = try Data(contentsOf: url)
        let choice = try XCTUnwrap(store.planTransfer(for: original.id, to: plan.id))
        let stage = try XCTUnwrap(choice.stageOption)
        XCTAssertEqual(stage.label, "In progress")
        XCTAssertEqual(store.standaloneTasks, [original])
        XCTAssertEqual(try Data(contentsOf: url), originalBytes)
        refuseWrite = true
        XCTAssertFalse(store.moveTask(toPlan: choice, keepingStage: true))
        XCTAssertEqual(store.standaloneTasks, [original])
        XCTAssertEqual(store.plan(for: plan.id), plan)
        XCTAssertEqual(try Data(contentsOf: url), originalBytes)
        refuseWrite = false
        XCTAssertTrue(store.moveTask(toPlan: choice, keepingStage: true))
        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertEqual(reopened.plan(for: plan.id)?.workflow, stage.workflow)
        let moved = try XCTUnwrap(reopened.planTasks(for: plan.id).first)
        XCTAssertEqual(moved.id, original.id)
        XCTAssertEqual(moved.description, original.description)
        XCTAssertEqual(moved.reminder, original.reminder)
        XCTAssertEqual(moved.progressMarkerID, stage.markerID)
        XCTAssertNil(moved.groupID)
    }

    func testTransferCanUsePlanWorkflowWithoutAddingAnUnmatchedStage() throws {
        let plan = TaskPlan(title: "Publish", workflow: ProgressConfiguration(isEnabled: true, markers: [ProgressMarker(label: "Draft")]))
        let task = TaskItem(title: "Review", progressMarkerID: doing.id)
        var data = PlanningData(tasks: [task], groups: [], progressConfiguration: ProgressConfiguration(isEnabled: true))
        data.plans = [plan]
        let store = TaskStore(sampleData: data)
        let choice = try XCTUnwrap(store.planTransfer(for: task.id, to: plan.id))
        XCTAssertNotNil(choice.stageOption)
        XCTAssertTrue(store.moveTask(toPlan: choice))
        XCTAssertEqual(store.plan(for: plan.id), plan)
        XCTAssertEqual(store.planTasks(for: plan.id).first?.progressMarkerID, plan.workflow.markers[0].id)
    }

    func testDeletingPlanPreservesEveryTaskAndRollsBackOnWriteFailure() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let matchingStage = ProgressMarker(label: "IN PROGRESS")
        let customStage = ProgressMarker(label: "Review")
        let plan = TaskPlan(title: "Publication", workflow: ProgressConfiguration(isEnabled: true, markers: [matchingStage, customStage]))
        let other = TaskPlan(title: "Other plan")
        let dueDate = TaskDueDate(Date(timeIntervalSince1970: 1_800_000_000))
        let active = TaskItem(title: "Draft", description: "Notes", reminder: ReminderSettings(isEnabled: true),
                              progressMarkerID: matchingStage.id, planID: plan.id, dueDate: dueDate)
        let completed = TaskItem(title: "Edited", isCompleted: true, progressMarkerID: customStage.id, planID: plan.id)
        let archived = TaskItem(title: "Published", isCompleted: true, archivedAt: Date(timeIntervalSince1970: 1),
                                progressMarkerID: matchingStage.id, planID: plan.id)
        let unrelated = TaskItem(title: "Other task", planID: other.id)
        var data = PlanningData(tasks: [active, completed, archived, unrelated], groups: [],
                                progressConfiguration: ProgressConfiguration(isEnabled: true))
        data.version = 5
        data.plans = [plan, other]
        let bytes = try JSONEncoder().encode(data)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: url, options: .atomic)

        let scheduler = ProgressReminderSpy()
        var refuseWrite = true
        let store = TaskStore(storageURL: url, notifications: scheduler, write: { data, url in
            if refuseWrite { throw CocoaError(.fileWriteOutOfSpace) }
            try data.write(to: url, options: .atomic)
        })
        store.retryReminder(for: active.id)
        await store.waitForReminder(for: active.id)
        XCTAssertEqual(store.planTasks(for: plan.id), [active, completed, archived])
        XCTAssertFalse(store.deletePlan(id: plan.id))
        XCTAssertEqual(store.tasks, data.tasks)
        XCTAssertEqual(store.plans, [plan, other])
        XCTAssertEqual(try Data(contentsOf: url), bytes)

        refuseWrite = false
        XCTAssertTrue(store.deletePlan(id: plan.id))
        XCTAssertTrue(store.planTasks(for: plan.id).isEmpty)
        await store.waitForReminder(for: active.id)
        XCTAssertEqual(scheduler.scheduled, [active.id])
        XCTAssertTrue(scheduler.cancelled.isEmpty)
        let reopened = TaskStore(storageURL: url, notifications: nil)
        XCTAssertEqual(reopened.plans, [other])
        XCTAssertEqual(reopened.planTasks(for: other.id), [unrelated])
        for (original, markerID) in [(active, doing.id), (completed, todo.id), (archived, doing.id)] {
            var expected = original
            expected.planID = nil
            expected.progressMarkerID = markerID
            XCTAssertEqual(reopened.tasks.first { $0.id == original.id }, expected)
        }
        XCTAssertEqual(reopened.standaloneTasks.map(\.id), [active.id])
        XCTAssertEqual(reopened.completedTasks.map(\.id), [completed.id])
        XCTAssertEqual(reopened.archivedTasks.map(\.id), [archived.id])
    }
}
