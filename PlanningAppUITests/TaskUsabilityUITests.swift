import XCTest

final class TaskUsabilityUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-sample-data", "-ui-testing", "-reset-test-preferences"]
        app.launch()
        app.launchArguments.removeAll { $0 == "-reset-test-preferences" }
    }

    private func assertDisappears(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 4), .completed, file: file, line: line)
    }

    private func launchEmptyActive() {
        app.terminate()
        app.launchArguments += ["-short-completed-data"]
        app.launch()
        XCTAssertTrue(app.buttons["task.emptyActive"].waitForExistence(timeout: 3))
    }

    private func openNewTask(title: String) {
        app.buttons["task.add"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        let field = app.textFields["task.title"]
        field.tap()
        field.typeText(title)
        app.keyboards.buttons["Done"].tap()
        assertDisappears(app.keyboards.firstMatch)
    }

    private func dismissKeyboardByDraggingForm() {
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["keyboard.dismiss"].exists)
        let form = app.collectionViews.firstMatch
        // The collection's accessibility frame extends behind the keyboard.
        // Begin on visible form content, above its keyboard-dismiss footer.
        let visibleBottom = min(form.frame.maxY, app.buttons["keyboard.dismiss"].frame.minY)
        let startY = max(form.frame.minY + 30, visibleBottom - 60)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let x = form.frame.minX + 8 - app.frame.minX
        let start = origin.withOffset(CGVector(dx: x, dy: startY - app.frame.minY))
        // Stop within the keyboard so the gesture does not become a full-sheet dismissal.
        let endY = min(app.frame.height * 0.95, app.keyboards.firstMatch.frame.midY - app.frame.minY)
        let end = origin.withOffset(CGVector(dx: x, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        assertDisappears(app.keyboards.firstMatch)
        assertDisappears(app.buttons["keyboard.dismiss"])
    }

    func testTaskTextOpensDetailsAndOnlyCircleChangesCompletion() {
        let title = "Plan the week"
        app.buttons["Task details: \(title)"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Complete \(title)"].exists)
        app.buttons["Complete \(title)"].tap()
        app.buttons["tab.completed"].tap()
        XCTAssertTrue(app.buttons["Mark \(title) active"].waitForExistence(timeout: 3))
        app.buttons["Task details: \(title)"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Mark \(title) active"].exists)
        app.buttons["Mark \(title) active"].tap()
        app.buttons["tab.active"].tap()
        XCTAssertTrue(app.buttons["Complete \(title)"].waitForExistence(timeout: 3))
    }

    func testEmptyActiveCanvasAndHeaderOpenCreationWithoutCapturingTabs() {
        launchEmptyActive()
        let canvas = app.buttons["task.emptyActive"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Add a plan"].exists)
        XCTAssertEqual(canvas.images.count, 0)
        for position in [CGVector(dx: 0.05, dy: 0.05), CGVector(dx: 0.5, dy: 0.45), CGVector(dx: 0.95, dy: 0.8)] {
            canvas.coordinate(withNormalizedOffset: position).tap()
            XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
            app.buttons["Cancel"].tap()
            XCTAssertTrue(canvas.waitForExistence(timeout: 3))
        }
        app.staticTexts["page.title"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        // Capture the settled Active header before exercising the tab crossfade.
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Empty Active canvas without image or extra button"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["tab.completed"].tap()
        XCTAssertEqual(app.staticTexts["page.title"].label, "Completed")
        XCTAssertFalse(app.navigationBars["New Task"].exists)
        app.buttons["tab.active"].tap()
    }

    func testCompletingLastActiveTaskRestoresEmptyCanvasAndNavigation() {
        launchEmptyActive()
        let largeTitleHeight = app.staticTexts["page.title"].frame.height
        openNewTask(title: "Last active plan")
        app.buttons["task.save"].tap()
        let completion = app.buttons["Complete Last active plan"]
        XCTAssertTrue(completion.waitForExistence(timeout: 3))
        completion.tap()
        XCTAssertTrue(app.buttons["task.emptyActive"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.staticTexts["page.title"].frame.height, largeTitleHeight, accuracy: 2)
        XCTAssertTrue(app.buttons["tab.settings"].isHittable)
        app.buttons["task.emptyActive"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
    }

    func testTitleDoneAndKeyboardControlDismissWithoutSaving() {
        launchEmptyActive()
        openNewTask(title: "Keyboard usability")
        XCTAssertTrue(app.navigationBars["New Task"].exists)
        app.textFields["task.title"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3))
        app.buttons["keyboard.dismiss"].tap()
        assertDisappears(app.keyboards.firstMatch)
        let description = app.textViews["task.description"]
        description.tap()
        description.typeText("First line\nSecond line")
        app.buttons["keyboard.dismiss"].tap()
        assertDisappears(app.keyboards.firstMatch)
        XCTAssertTrue((description.value as? String)?.contains("\n") == true)
        XCTAssertTrue(app.navigationBars["New Task"].exists)
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.buttons["task.emptyActive"].waitForExistence(timeout: 3))
    }

    func testInteractiveKeyboardDismissalKeepsTaskDraftWithoutSaving() {
        launchEmptyActive()
        app.buttons["task.add"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        let title = app.textFields["task.title"]
        title.tap()
        title.typeText("Unsubmitted task draft")
        dismissKeyboardByDraggingForm()
        XCTAssertEqual(title.value as? String, "Unsubmitted task draft")
        XCTAssertTrue(app.navigationBars["New Task"].exists)

        let description = app.textViews["task.description"]
        for _ in 0..<3 where !description.isHittable { app.collectionViews.firstMatch.swipeUp() }
        description.tap()
        description.typeText("First line\nSecond line")
        dismissKeyboardByDraggingForm()
        XCTAssertEqual(description.value as? String, "First line\nSecond line")
        XCTAssertTrue(app.navigationBars["New Task"].exists)
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.buttons["task.emptyActive"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Complete Unsubmitted task draft"].exists)
    }

    func testInteractiveKeyboardDismissalKeepsNewGroupDraftWithoutCreatingIt() {
        launchEmptyActive()
        openNewTask(title: "Draft with group")
        let picker = app.buttons["task.group"]
        picker.tap()
        app.buttons["New group"].tap()
        XCTAssertTrue(app.navigationBars["New group"].waitForExistence(timeout: 3))
        let name = app.textFields["group.name"]
        name.tap()
        name.typeText("Unsubmitted group")
        dismissKeyboardByDraggingForm()
        XCTAssertEqual(name.value as? String, "Unsubmitted group")
        XCTAssertTrue(app.buttons["group.create"].isEnabled)
        app.navigationBars["New group"].buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        XCTAssertFalse((picker.label + " " + String(describing: picker.value)).contains("Unsubmitted group"))
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.buttons["task.emptyActive"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Complete Draft with group"].exists)
    }

    func testGroupSelectorCreatesSelectsAndCancelsNewGroups() {
        launchEmptyActive()
        app.buttons["tab.settings"].tap()
        app.buttons["appearance.light"].tap()
        app.buttons["tab.active"].tap()
        openNewTask(title: "Grouped task")
        XCTAssertFalse(app.textFields["New group"].exists)
        let picker = app.buttons["task.group"]
        picker.tap()
        app.buttons["New group"].tap()
        XCTAssertTrue(app.navigationBars["New group"].waitForExistence(timeout: 3))
        app.textFields["group.name"].tap()
        app.textFields["group.name"].typeText("Weekend plans")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "New group form in light appearance"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["group.create"].tap()
        assertDisappears(app.navigationBars["New group"])
        XCTAssertTrue((picker.label + " " + String(describing: picker.value)).contains("Weekend plans"))
        picker.tap()
        app.buttons["New group"].tap()
        app.textFields["group.name"].tap()
        app.textFields["group.name"].typeText("Weekend plans")
        XCTAssertFalse(app.buttons["group.create"].isEnabled)
        app.navigationBars["New group"].buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue((picker.label + " " + String(describing: picker.value)).contains("Weekend plans"))
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Grouped task"].waitForExistence(timeout: 3))
        app.buttons["Task details: Grouped task"].tap()
        XCTAssertTrue((picker.label + " " + String(describing: picker.value)).contains("Weekend plans"))
    }

    func testWeeklyReminderOffersWeekdayAndTimeAndKeepsSelection() {
        launchEmptyActive()
        openNewTask(title: "Weekly reminder check")
        let enabled = app.switches["reminder.enabled"]
        enabled.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(enabled.value as? String, "1")
        app.segmentedControls["reminder.frequency"].buttons["Weekly"].tap()
        let day = app.buttons["reminder.weekday"]
        XCTAssertTrue(day.waitForExistence(timeout: 3))
        day.tap()
        app.buttons[Calendar.current.weekdaySymbols[5]].tap()
        XCTAssertTrue(app.datePickers["reminder.time"].exists)
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Weekly reminder check"].waitForExistence(timeout: 3))
        app.buttons["Task details: Weekly reminder check"].tap()
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(app.segmentedControls["reminder.frequency"].buttons["Weekly"].isSelected)
        XCTAssertTrue((day.label + " " + String(describing: day.value)).contains(Calendar.current.weekdaySymbols[5]))
        app.segmentedControls["reminder.frequency"].buttons["Daily"].tap()
        XCTAssertFalse(day.exists)
        app.segmentedControls["reminder.frequency"].buttons["Weekly"].tap()
        XCTAssertTrue((day.label + " " + String(describing: day.value)).contains(Calendar.current.weekdaySymbols[5]))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Weekly reminder weekday and time"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}

extension TaskUsabilityUITests {
    func testActiveSeparatesPlansAndStandaloneTasksAndShowsPlanProgress() {
        launchEmptyActive()
        app.buttons["task.add"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        app.buttons["Plan"].tap()
        let planTitle = app.textFields["plan.title"]
        XCTAssertTrue(planTitle.waitForExistence(timeout: 3))
        planTitle.tap()
        planTitle.typeText("Publish a case study")
        app.keyboards.buttons["Done"].tap()
        let description = app.textViews["plan.description"]
        description.tap()
        description.typeText("Prepare the draft")
        app.buttons["keyboard.dismiss"].tap()
        let stages = app.buttons["plan.stages"]
        for _ in 0..<2 where !stages.isHittable { app.collectionViews.firstMatch.swipeUp() }
        stages.tap()
        XCTAssertTrue(app.navigationBars["Workflow"].waitForExistence(timeout: 3))
        app.buttons["progress.addLabel"].tap()
        XCTAssertTrue(app.navigationBars["New label"].waitForExistence(timeout: 3))
        let multiline = app.textViews["progress.labelName"]
        let stage = multiline.exists ? multiline : app.textFields["progress.labelName"]
        stage.tap()
        stage.typeText("Waiting")
        app.buttons["progress.saveLabel"].tap()
        XCTAssertTrue(app.buttons["Edit Waiting"].waitForExistence(timeout: 3))
        app.buttons["progress.saveLabels"].tap()
        let creation = app.navigationBars["New Plan"]
        XCTAssertTrue(creation.waitForExistence(timeout: 3))
        creation.buttons["plan.save"].tap()

        let add = app.buttons["plan.task.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["plan.details.description"].label, "Prepare the draft")
        app.buttons["plan.edit"].tap()
        XCTAssertTrue(app.navigationBars["Edit Plan"].waitForExistence(timeout: 3))
        XCTAssertEqual(planTitle.value as? String, "Publish a case study")
        planTitle.tap()
        planTitle.typeText(" together")
        app.keyboards.buttons["Done"].tap()
        app.navigationBars["Edit Plan"].buttons["plan.save"].tap()
        let planDetail = app.navigationBars["Publish a case study together"]
        XCTAssertTrue(planDetail.waitForExistence(timeout: 3))
        planDetail.buttons["Done"].tap()

        let plan = app.buttons["plan.row.Publish a case study together"]
        XCTAssertTrue(plan.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Standalone tasks"].exists)
        XCTAssertTrue(plan.staticTexts["No tasks yet"].exists)

        let list = app.scrollViews["taskList.active"]
        list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)).tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Plan"].exists)
        app.buttons["Cancel"].tap()
        assertDisappears(app.navigationBars["New Task"])

        plan.tap()
        XCTAssertTrue(add.waitForExistence(timeout: 3))
        add.tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Plan"].exists)
        title.tap()
        title.typeText("Review draft")
        app.buttons["task.save"].tap()
        let completion = app.buttons["Complete Review draft"]
        XCTAssertTrue(completion.waitForExistence(timeout: 3))
        completion.tap()
        XCTAssertTrue(app.buttons["Mark Review draft active"].waitForExistence(timeout: 3))
        app.buttons["Actions for Review draft"].tap()
        app.buttons["Copy"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertFalse(completion.exists)
        app.buttons["Actions for Review draft"].tap()
        app.buttons["Copy"].tap()
        let copyEditor = app.navigationBars["New Task"]
        XCTAssertTrue(copyEditor.waitForExistence(timeout: 3))
        XCTAssertEqual(title.value as? String, "Review draft")
        title.tap()
        title.typeText(" copy")
        copyEditor.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Review draft copy"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Mark Review draft active"].exists)
        planDetail.buttons["Done"].tap()
        XCTAssertTrue(plan.staticTexts["1 of 2 tasks complete"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Mark Review draft active"].exists)
        openNewTask(title: "Buy coffee")
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Buy coffee"].waitForExistence(timeout: 3))
        XCTAssertTrue(plan.staticTexts["1 of 2 tasks complete"].exists)
    }

    func testSwitchingCreationKindPreservesBothDraftsUntilDiscard() {
        launchEmptyActive()
        openNewTask(title: "Task draft")
        app.buttons["Plan"].tap()
        let planTitle = app.textFields["plan.title"]
        XCTAssertTrue(planTitle.waitForExistence(timeout: 3))
        planTitle.tap()
        planTitle.typeText("Plan draft")
        app.keyboards.buttons["Done"].tap()
        app.buttons["Task"].tap()
        XCTAssertEqual(app.textFields["task.title"].value as? String, "Task draft")
        app.buttons["Plan"].tap()
        XCTAssertEqual(planTitle.value as? String, "Plan draft")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.alerts["Discard changes?"].waitForExistence(timeout: 3))
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.buttons["task.emptyActive"].waitForExistence(timeout: 3))
    }

    func testDraggingStandaloneTaskOntoAPlanMovesItWithoutPrompting() {
        launchEmptyActive()
        createPublicationPlan()
        openNewTask(title: "Draft")
        app.buttons["task.save"].tap()
        let task = app.buttons["Task details: Draft"]
        XCTAssertTrue(task.waitForExistence(timeout: 3))
        let plan = app.buttons["plan.row.Publication"]
        XCTAssertTrue(plan.isHittable)
        task.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.55, thenDragTo: plan.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        XCTAssertTrue(plan.staticTexts["0 of 1 tasks complete"].waitForExistence(timeout: 4))
        XCTAssertFalse(task.exists)
        plan.tap()
        XCTAssertTrue(task.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["To do"].exists)
    }

    func testMovingAdvancedTaskCanEnableWorkflowInThePlan() {
        launchEmptyActive()
        createPublicationPlan(workflowEnabled: false)
        app.buttons["tab.settings"].tap()
        let progress = app.switches["settings.taskProgress"]
        let settings = app.scrollViews["settings.scroll"]
        for _ in 0..<4 where !progress.isHittable {
            let start = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let end = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        progress.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(progress.value as? String, "1")
        if app.buttons["navigation.expand"].exists { app.buttons["navigation.expand"].tap() }
        app.buttons["tab.active"].tap()
        openNewTask(title: "Draft")
        let slider = app.sliders["task.progressSlider"]
        for _ in 0..<2 where !slider.isHittable { app.collectionViews.firstMatch.swipeUp() }
        slider.adjust(toNormalizedSliderPosition: 1)
        app.buttons["task.save"].tap()
        let task = app.buttons["Task details: Draft"]
        XCTAssertTrue(task.waitForExistence(timeout: 3))
        app.buttons["Actions for Draft"].tap()
        app.buttons["Move to plan"].tap()
        XCTAssertTrue(app.navigationBars["Move to Plan"].waitForExistence(timeout: 3))
        app.buttons["Publication"].tap()
        let enable = app.buttons["Enable workflow and keep In progress"]
        XCTAssertTrue(enable.waitForExistence(timeout: 4))
        enable.tap()
        let plan = app.buttons["plan.row.Publication"]
        XCTAssertTrue(plan.staticTexts["0 of 1 tasks complete"].waitForExistence(timeout: 4))
        plan.tap()
        XCTAssertTrue(task.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["In progress"].exists)
    }

    func testDeletingPlanReturnsToActiveAndKeepsItsTask() {
        launchEmptyActive()
        createPublicationPlan()
        let plan = app.buttons["plan.row.Publication"]
        plan.tap()
        let add = app.buttons["plan.task.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 4))
        add.tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        title.tap()
        title.typeText("Draft to keep")
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Draft to keep"].waitForExistence(timeout: 3))
        app.buttons["plan.edit"].tap()
        let delete = app.buttons["plan.delete"]
        XCTAssertTrue(app.navigationBars["Edit Plan"].waitForExistence(timeout: 3))
        for _ in 0..<3 where !delete.isHittable { app.collectionViews.firstMatch.swipeUp() }
        delete.tap()
        let alert = app.alerts["Delete plan?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        alert.buttons["Cancel"].tap()
        assertDisappears(alert)
        delete.tap()
        alert.buttons["Delete"].tap()
        assertDisappears(app.navigationBars["Publication"])
        XCTAssertFalse(plan.exists)
        XCTAssertTrue(app.buttons["Complete Draft to keep"].waitForExistence(timeout: 4))
    }

    func testPlanRowSwipesRevealDeleteAndPreserveScrolling() {
        createPublicationPlan()
        let plan = app.buttons["plan.row.Publication"]
        let remove = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'plan.remove.'")).firstMatch
        XCTAssertTrue(plan.isHittable)
        let start = plan.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -180)),
                    withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(app.buttons["navigation.expand"].waitForExistence(timeout: 3))
        XCTAssertFalse(remove.exists)
        let list = app.scrollViews["taskList.active"]
        list.swipeDown(velocity: .fast)
        list.swipeDown(velocity: .fast)

        plan.swipeLeft()
        XCTAssertTrue(remove.waitForExistence(timeout: 3))
        plan.swipeRight()
        assertDisappears(remove)
        plan.swipeLeft()
        XCTAssertTrue(remove.waitForExistence(timeout: 3))
        remove.tap()
        let alert = app.alerts["Delete plan?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Publication")).firstMatch.exists)
        alert.buttons["Cancel"].tap()
        assertDisappears(alert)
        XCTAssertTrue(plan.exists)
        remove.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 3))
        alert.buttons["Delete"].tap()
        assertDisappears(plan)
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
    }

    private func createPublicationPlan(workflowEnabled: Bool = true) {
        app.buttons["task.add"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        app.buttons["Plan"].tap()
        let title = app.textFields["plan.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        title.tap()
        title.typeText("Publication")
        app.keyboards.buttons["Done"].tap()
        if !workflowEnabled {
            let workflow = app.switches["plan.workflowEnabled"]
            for _ in 0..<2 where !workflow.isHittable { app.collectionViews.firstMatch.swipeUp() }
            workflow.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            XCTAssertEqual(workflow.value as? String, "0")
        }
        app.navigationBars["New Plan"].buttons["plan.save"].tap()
        let detail = app.navigationBars["Publication"]
        XCTAssertTrue(detail.waitForExistence(timeout: 5))
        detail.buttons["Done"].tap()
        assertDisappears(detail)
    }
}
