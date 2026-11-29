import XCTest

final class TaskProgressUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-sample-data", "-progress-data", "-ui-testing", "-reset-test-preferences"]
        app.launch()
    }

    private func showSettings() {
        if app.buttons["navigation.expand"].exists { app.buttons["navigation.expand"].tap() }
        app.buttons["tab.settings"].tap()
        let scroll = app.scrollViews["settings.scroll"]
        for _ in 0..<3 where !app.switches["settings.taskProgress"].isHittable { scroll.swipeUp() }
    }

    private func showActive() {
        if app.buttons["navigation.expand"].exists { app.buttons["navigation.expand"].tap() }
        app.buttons["tab.active"].tap()
    }

    private func enableProgress() {
        showSettings()
        let toggle = app.switches["settings.taskProgress"]
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1")
    }

    private func editLabels() {
        let button = app.buttons["settings.progressLabels"]
        if !button.isHittable { app.scrollViews["settings.scroll"].swipeUp() }
        button.tap()
        XCTAssertTrue(app.navigationBars["Progress labels"].waitForExistence(timeout: 3))
    }

    private func labelField() -> XCUIElement {
        let view = app.textViews["progress.labelName"]
        return view.exists ? view : app.textFields["progress.labelName"]
    }

    private func addLabel(_ label: String) {
        let add = app.buttons["progress.addLabel"]
        for _ in 0..<5 where !add.isHittable { app.collectionViews.firstMatch.swipeUp() }
        add.tap()
        XCTAssertTrue(app.navigationBars["New label"].waitForExistence(timeout: 3))
        let field = labelField()
        field.tap()
        field.typeText(label)
        app.buttons["progress.saveLabel"].tap()
        let created = app.buttons["Edit \(label)"]
        for _ in 0..<4 where !created.exists { app.collectionViews.firstMatch.swipeDown() }
        XCTAssertTrue(created.waitForExistence(timeout: 3))
    }

    private func saveLabels() {
        app.buttons["progress.saveLabels"].tap()
        let dismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.navigationBars["Progress labels"])
        XCTAssertEqual(XCTWaiter.wait(for: [dismissed], timeout: 3), .completed)
        XCTAssertTrue(app.buttons["settings.progressLabels"].exists)
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchOrphanedTask(progressEnabled: Bool, paired: Bool = false, largeText: Bool = false) {
        app.terminate()
        app.launchArguments += ["-orphaned-data"]
        if progressEnabled { app.launchArguments += ["-progress-enabled"] }
        if paired { app.launchArguments += ["-orphaned-pair"] }
        if largeText { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"] }
        app.launch()
        XCTAssertTrue(app.buttons["Task details: Plan the week"].waitForExistence(timeout: 3))
    }

    func testOrphanedProgressTaskCanBeEditedAndSaved() {
        launchOrphanedTask(progressEnabled: true)
        let details = app.buttons["Task details: Plan the week"]
        let list = app.scrollViews["taskList.active"]
        for _ in 0..<4 where !details.isHittable || details.frame.midY > app.otherElements["navigation.bar"].frame.minY {
            list.swipeUp()
        }
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["task.group"].label.contains("General"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "To do")
        let title = app.textFields["task.title"]
        title.tap()
        title.typeText(" updated")
        app.buttons["task.save"].tap()
        let updated = app.buttons["Complete Plan the week updated"]
        XCTAssertTrue(updated.waitForExistence(timeout: 3), "Saving the displayed fallback progress must not leave the editor stuck open")
        app.buttons["Task details: Plan the week updated"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertEqual(title.value as? String, "Plan the week updated")
        XCTAssertTrue(app.buttons["task.group"].label.contains("General"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "To do")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(updated.waitForExistence(timeout: 3))
    }

    func testOrphanedMetadataDoesNotBlockEditingWithProgressDisabled() {
        launchOrphanedTask(progressEnabled: false)
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.sliders["task.progressSlider"].exists)
        XCTAssertFalse(app.staticTexts["task.progressLabel"].exists)
        let title = app.textFields["task.title"]
        title.tap()
        title.typeText(" updated")
        app.buttons["task.save"].tap()
        let updated = app.buttons["Complete Plan the week updated"]
        XCTAssertTrue(updated.waitForExistence(timeout: 3), "Hidden progress metadata must not prevent an ordinary task edit")
        app.buttons["Task details: Plan the week updated"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertEqual(title.value as? String, "Plan the week updated")
        XCTAssertFalse(app.sliders["task.progressSlider"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(updated.waitForExistence(timeout: 3))
    }

    func testDraggingOntoOrphanedGeneralTaskUsesDisplayedGroupAndProgress() {
        launchOrphanedTask(progressEnabled: true)
        app.buttons["Task details: Review the project notes"].tap()
        let slider = app.sliders["task.progressSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 3))
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
        app.buttons["task.save"].tap()

        let source = app.buttons["Task details: Review the project notes"]
        let target = app.buttons["Task details: Plan the week"]
        XCTAssertTrue(source.waitForExistence(timeout: 3))
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Progress for Review the project notes")).firstMatch
        XCTAssertEqual(bar.value as? String, "In progress")
        let list = app.scrollViews["taskList.active"]
        for _ in 0..<3 where target.frame.maxY > app.otherElements["navigation.bar"].frame.minY - 8 {
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.75))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.67))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        let general = app.staticTexts["task.groupHeader.general"]
        XCTAssertTrue(source.isHittable)
        XCTAssertTrue(target.isHittable)
        XCTAssertGreaterThan(target.frame.minY, general.frame.maxY)
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.55, thenDragTo: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        XCTAssertEqual(bar.value as? String, "To do")
        XCTAssertGreaterThan(source.frame.minY, general.frame.maxY)
        XCTAssertLessThan(source.frame.midY, target.frame.midY)
        source.tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["task.group"].label.contains("General"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "To do")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Complete Review the project notes"].waitForExistence(timeout: 3))
    }

    func testOrphanedPairDragSurvivesReorderingBeforeChangingProgressOnRelease() {
        exerciseOrphanedPairDrag(afterScrolling: false)
    }

    func testOrphanedPairDragAfterScrollingUsesCurrentHeaderGeometry() {
        exerciseOrphanedPairDrag(afterScrolling: true)
    }

    private func exerciseOrphanedPairDrag(afterScrolling: Bool) {
        launchOrphanedTask(progressEnabled: true, paired: true, largeText: afterScrolling)
        let source = app.buttons["Task details: Plan the week"]
        let peer = app.buttons["Task details: Review the project notes"]
        let target = app.staticTexts["progress.section.general.00000000-0000-0000-0000-000000000002"]
        XCTAssertTrue(peer.waitForExistence(timeout: 3))
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        let list = app.scrollViews["taskList.active"]
        let navigation = app.otherElements["navigation.bar"]
        if afterScrolling {
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.8))
                .press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
            XCTAssertTrue(app.buttons["navigation.expand"].waitForExistence(timeout: 3))
        }
        for _ in 0..<4 where target.frame.maxY > navigation.frame.minY - 8 {
            // Reveal the drop heading above navigation, keeping the source row onscreen.
            let remaining = target.frame.maxY - (navigation.frame.minY - 8)
            let distance = min(max(remaining, 24), list.frame.height * 0.45)
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.75))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(source.isHittable)
        XCTAssertTrue(peer.isHittable)
        XCTAssertTrue(target.isHittable, "Drop heading \(target.frame), list \(list.frame), navigation \(navigation.frame)")
        XCTAssertLessThan(source.frame.midY, peer.frame.midY)
        XCTAssertGreaterThan(target.frame.minY, peer.frame.maxY)
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Progress for Plan the week")).firstMatch
        XCTAssertEqual(bar.value as? String, "To do")

        // Cross the peer slowly while held, then enter the next label before release.
        // The text label is left-aligned; keep x inside the full-width drop region
        // so a short narrow-screen path cannot be interpreted as a horizontal swipe.
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let destination = origin.withOffset(CGVector(dx: source.frame.midX - app.frame.minX,
                                                    dy: target.frame.midY - app.frame.minY))
        let geometry = XCTAttachment(string: "Source: \(source.frame), peer: \(peer.frame), target: \(target.frame)")
        geometry.name = "Orphan pair drag geometry"
        geometry.lifetime = .keepAlways
        add(geometry)
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.55, thenDragTo: destination,
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        screenshot("Orphan pair after continuing a vertical drag")
        let applied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "In progress"), object: bar)
        let result = XCTWaiter.wait(for: [applied], timeout: 3)
        XCTAssertEqual(result, .completed)
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
        XCTAssertTrue(app.buttons["Complete Review the project notes"].exists)
        for _ in 0..<4 where source.frame.maxY > navigation.frame.minY - 8 {
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.75))
                .press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.67)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(source.isHittable)
        XCTAssertTrue(peer.isHittable)
        source.tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["task.group"].label.contains("General"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(source.waitForExistence(timeout: 3))
        XCTAssertTrue(peer.exists)
    }

    func testProgressStartsOffAndExpandsLabelsOnlyWhenEnabled() {
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertFalse(app.sliders["task.progressSlider"].exists)
        app.buttons["Cancel"].tap()
        showSettings()
        XCTAssertEqual(app.switches["settings.taskProgress"].value as? String, "0")
        XCTAssertFalse(app.buttons["settings.progressLabels"].exists)
        let toggle = app.switches["settings.taskProgress"]
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts["To do"].exists)
        XCTAssertTrue(app.staticTexts["In progress"].exists)
        screenshot("Expanded task progress settings")
        showActive()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'task.progress.'")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
    }

    func testDetailSliderChangesLabelWithoutCompletingAndDisableRetainsIt() {
        enableProgress()
        showActive()
        app.buttons["Task details: Plan the week"].tap()
        let slider = app.sliders["task.progressSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 3))
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
        screenshot("Stepped progress slider in task details")
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Plan the week"].waitForExistence(timeout: 3))
        XCTAssertGreaterThan(app.buttons["Complete Plan the week"].frame.midY, app.buttons["Complete Review the project notes"].frame.midY)
        showSettings()
        let toggle = app.switches["settings.taskProgress"]
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        showActive()
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertFalse(slider.exists)
        app.buttons["Cancel"].tap()
        enableProgress()
        showActive()
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
    }

    func testDragIntoEmptyProgressSectionChangesLabelAndCanReturn() {
        enableProgress()
        showActive()
        let sectionID = "progress.section.2AD6EE26-6CE2-599C-A474-B493C1AFD50A.00000000-0000-0000-0000-000000000002"
        let target = app.staticTexts[sectionID]
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        let start = app.buttons["Task details: Plan the week"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.55, thenDragTo: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        XCTAssertTrue(app.buttons["tab.active"].exists)
        XCTAssertFalse(app.buttons["navigation.expand"].exists)
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
        app.buttons["Cancel"].tap()
        screenshot("Task moved into In progress by dragging")
        let todoID = "progress.section.2AD6EE26-6CE2-599C-A474-B493C1AFD50A.00000000-0000-0000-0000-000000000001"
        let back = app.buttons["Task details: Plan the week"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        back.press(forDuration: 0.55, thenDragTo: app.staticTexts[todoID].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "To do")
    }

    func testEmptyGroupDropTargetMatchesTaskCardWithProgressDisabled() {
        let target = dropArea("task.groupDrop.9AF80E3E-F57D-5B52-9F0C-5BB30350F75F")
        let card = dropArea("task.card.Plan the week")
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        XCTAssertTrue(card.exists)
        XCTAssertGreaterThanOrEqual(target.frame.height, card.frame.height - 1)
        XCTAssertLessThanOrEqual(target.frame.height, card.frame.height + 5,
                                 "The empty group should match a task card, allowing its existing top inset")

        dragTaskNearBottom(of: target)
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["task.group"].label.contains("Personal"))
        XCTAssertFalse(app.sliders["task.progressSlider"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
    }

    func testEmptyProgressDropTargetMatchesTaskCardAndAcceptsLowerEdgeDrop() {
        enableProgress()
        showActive()
        let target = dropArea("progress.drop.2AD6EE26-6CE2-599C-A474-B493C1AFD50A.00000000-0000-0000-0000-000000000002")
        let card = dropArea("task.card.Plan the week")
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        XCTAssertTrue(card.exists)
        XCTAssertEqual(target.frame.height, card.frame.height, accuracy: 1,
                       "An empty progress lane should have the same height as a standard progress task")

        dragTaskNearBottom(of: target)
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["task.group"].label.contains("This week"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
    }

    func testEmptyProgressDropAreaRemainsUsableAtAccessibilityTextSize() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        // One active card leaves room for its complete drop region on a narrow phone.
        app.buttons["Complete Review the project notes"].tap()
        enableProgress()
        showActive()
        let target = dropArea("progress.drop.2AD6EE26-6CE2-599C-A474-B493C1AFD50A.00000000-0000-0000-0000-000000000002")
        XCTAssertTrue(target.waitForExistence(timeout: 3))
        XCTAssertGreaterThanOrEqual(target.frame.height, 84)
        let label = app.staticTexts["progress.section.2AD6EE26-6CE2-599C-A474-B493C1AFD50A.00000000-0000-0000-0000-000000000002"]
        XCTAssertGreaterThanOrEqual(label.frame.minY, target.frame.minY)
        XCTAssertLessThanOrEqual(label.frame.maxY, target.frame.maxY)

        dragTaskNearBottom(of: target)
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
        let bar = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Progress for Plan the week")).firstMatch
        XCTAssertEqual(bar.value as? String, "In progress")
        screenshot("Task-sized empty progress drop region at accessibility text size")
    }

    private func dropArea(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func dragTaskNearBottom(of target: XCUIElement) {
        let source = app.buttons["Task details: Plan the week"]
        let list = app.scrollViews["taskList.active"]
        let navigation = app.otherElements["navigation.bar"]
        for _ in 0..<4 where target.frame.maxY > navigation.frame.minY - 8 {
            list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.75))
                .press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.67)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertTrue(source.isHittable)
        XCTAssertTrue(target.isHittable)
        XCTAssertLessThan(target.frame.maxY, navigation.frame.minY,
                          "Prepare the full target above navigation before beginning the task drag")
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let destination = origin.withOffset(CGVector(dx: source.frame.midX - app.frame.minX,
                                                    dy: target.frame.maxY - 8 - app.frame.minY))
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.55, thenDragTo: destination,
                   withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    func testDraggingBetweenTaskGroupsMovesTheTaskAndAppliesTheTargetLabel() {
        enableProgress()
        showActive()
        let personal = app.staticTexts["task.groupHeader.9AF80E3E-F57D-5B52-9F0C-5BB30350F75F"]
        let first = app.buttons["Task details: Plan the week"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        first.press(forDuration: 0.55, thenDragTo: personal.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["task.group"].label.contains("Personal"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "To do")
        app.buttons["Cancel"].tap()
        let target = app.staticTexts["progress.section.9AF80E3E-F57D-5B52-9F0C-5BB30350F75F.00000000-0000-0000-0000-000000000002"]
        if target.frame.midY > app.otherElements["navigation.bar"].frame.minY - 8 {
            let list = app.scrollViews["taskList.active"]
            let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.75))
            let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.68))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        let second = app.buttons["Task details: Review the project notes"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        second.press(forDuration: 0.55, thenDragTo: target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        app.buttons["Task details: Review the project notes"].tap()
        XCTAssertTrue(app.buttons["task.group"].label.contains("Personal"))
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "In progress")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Complete Review the project notes"].exists)
        screenshot("Nested progress sections after moving between task groups")
    }

    func testLabelEditorCanAddRenameReorderAndCancelDrafts() {
        enableProgress()
        editLabels()
        addLabel("Draft")
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertFalse(app.staticTexts["Draft"].exists)
        editLabels()
        addLabel("Draft")
        app.buttons["Edit To do"].tap()
        XCTAssertTrue(app.navigationBars["Edit label"].waitForExistence(timeout: 3))
        let field = labelField()
        field.tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "Queued")
        app.buttons["progress.saveLabel"].tap()
        app.buttons["Edit"].tap()
        let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        XCTAssertEqual(handles.count, 3)
        let start = handles.element(boundBy: 2).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = handles.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.3, thenDragTo: end)
        screenshot("Editable and reorderable progress labels")
        saveLabels()
        XCTAssertLessThan(app.staticTexts["Draft"].frame.midY, app.staticTexts["In progress"].frame.midY)
        let startingLabel = app.staticTexts["Draft"].frame.midY < app.staticTexts["Queued"].frame.midY ? "Draft" : "Queued"
        showActive()
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "Queued")
        app.buttons["Cancel"].tap()
        app.buttons["task.add"].tap()
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, startingLabel)
    }

    func testLabelKeyboardDismissalKeepsDraftAndValidation() {
        enableProgress()
        editLabels()
        app.buttons["progress.addLabel"].tap()
        XCTAssertTrue(app.navigationBars["New label"].waitForExistence(timeout: 3))
        let field = labelField()
        let save = app.buttons["progress.saveLabel"]
        XCTAssertFalse(save.isEnabled)
        field.tap()
        field.typeText("To do")
        XCTAssertFalse(save.isEnabled)
        XCTAssertTrue(app.staticTexts["A label with this name already exists."].exists)
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 5) + "Waiting")
        XCTAssertTrue(save.isEnabled)
        screenshot("Progress label with keyboard dismiss control")
        app.buttons["keyboard.dismiss"].tap()
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.keyboards.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 3), .completed)
        XCTAssertEqual(field.value as? String, "Waiting")
        XCTAssertTrue(save.isEnabled)
        app.navigationBars["New label"].buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.navigationBars["Progress labels"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Edit Waiting"].exists)
        XCTAssertFalse(app.buttons["progress.saveLabels"].isEnabled)
    }

    func testProgressLabelsAndSliderRemainReadableInLightAccessibilityLayout() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        app.buttons["tab.settings"].tap()
        app.buttons["appearance.light"].tap()
        enableProgress()
        editLabels()
        let label = "Waiting for another look"
        addLabel(label)
        saveLabels()
        showActive()
        app.buttons["Task details: Plan the week"].tap()
        let slider = app.sliders["task.progressSlider"]
        for _ in 0..<4 where !slider.isHittable { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(slider.isHittable)
        slider.adjust(toNormalizedSliderPosition: 1)
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, label)
        XCTAssertTrue(slider.isHittable, "Changing a label must not push the slider offscreen")
        let form = app.collectionViews.firstMatch
        for _ in 0..<3 where app.staticTexts["task.progressLabel"].frame.maxY > form.frame.maxY - 16 {
            let start = form.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.85))
            let end = form.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.35))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        screenshot("Light progress details at accessibility text size")
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Plan the week"].waitForExistence(timeout: 3))
    }

    func testCustomLabelCanReplaceBothDefaultsAndSingleLabelHasNoSlider() {
        enableProgress()
        editLabels()
        addLabel("Working")
        app.buttons["Edit"].tap()
        for suffix in ["1", "2"] {
            let id = "progress.label.00000000-0000-0000-0000-00000000000\(suffix)"
            let row = app.collectionViews.firstMatch.cells.containing(.any, identifier: id).firstMatch
            XCTAssertTrue(row.exists)
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
            let delete = app.buttons.matching(NSPredicate(format: "label == 'Delete' OR label BEGINSWITH 'Delete '")).firstMatch
            if delete.exists { delete.tap() }
            XCTAssertFalse(row.exists)
        }
        saveLabels()
        showActive()
        app.buttons["Task details: Plan the week"].tap()
        XCTAssertEqual(app.staticTexts["task.progressLabel"].label, "Working")
        XCTAssertFalse(app.sliders["task.progressSlider"].exists)
    }
}
