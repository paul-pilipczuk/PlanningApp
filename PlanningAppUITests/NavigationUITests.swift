import XCTest

final class NavigationUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-sample-data", "-ui-testing", "-reset-test-preferences"]
        app.launch()
        app.launchArguments.removeAll { $0 == "-reset-test-preferences" }
    }

    private func scrollThroughGutter(_ list: XCUIElement) {
        // Preserve the existing row-drag interaction; scroll using the list margin.
        let start = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.8))
        let end = list.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.25))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    func testFourDestinationsAndAppearance() {
        XCTAssertTrue(app.buttons["tab.active"].waitForExistence(timeout: 5))
        app.buttons["tab.completed"].tap()
        XCTAssertTrue(app.staticTexts["page.title"].label == "Completed")
        app.buttons["tab.archived"].tap()
        XCTAssertTrue(app.buttons["Archived task: Archive sample plan 1"].exists)
        app.buttons["tab.settings"].tap()
        XCTAssertTrue(app.staticTexts["page.title"].label == "Settings")
        app.buttons["appearance.light"].tap()
        XCTAssertTrue(app.buttons["appearance.light"].isSelected)
        let light = XCTAttachment(screenshot: app.screenshot())
        light.name = "Light appearance"
        light.lifetime = .keepAlways
        add(light)
        app.terminate()
        app.launch()
        app.buttons["tab.settings"].tap()
        XCTAssertTrue(app.buttons["appearance.light"].isSelected)
        app.buttons["tab.active"].tap()
        XCTAssertTrue(app.staticTexts["page.title"].label == "Active")
    }

    func testSkippingTabsKeepsSelectionAndHeaderInSync() {
        let navigation = app.otherElements["navigation.bar"]
        XCTAssertTrue(navigation.waitForExistence(timeout: 3))
        let initialFrame = navigation.frame
        for tab in ["settings", "active", "archived", "completed", "settings", "archived", "active"] {
            let button = app.buttons["tab.\(tab)"]
            button.tap()
            XCTAssertTrue(button.isSelected)
            XCTAssertEqual(app.staticTexts["page.title"].label.lowercased(), tab)
            XCTAssertEqual(navigation.frame.minX, initialFrame.minX, accuracy: 1)
            XCTAssertEqual(navigation.frame.minY, initialFrame.minY, accuracy: 1)
            XCTAssertEqual(navigation.frame.width, initialFrame.width, accuracy: 1)
            XCTAssertEqual(navigation.frame.height, initialFrame.height, accuracy: 1)
        }
        let title = app.staticTexts["page.title"]
        let add = app.buttons["task.add"]
        XCTAssertTrue(add.isHittable)
        XCTAssertLessThan(abs(title.frame.midY - add.frame.midY), 20)
        add.tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
    }

    func testScrollingCollapsesToLeadingCircleAndTapExpands() {
        let tab = app.buttons["tab.active"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        app.buttons["tab.settings"].tap()
        app.buttons["appearance.dark"].tap()
        app.buttons["tab.active"].tap()
        let list = app.scrollViews["taskList.active"]
        XCTAssertGreaterThan(list.frame.maxY, tab.frame.minY)
        let largeTitleHeight = app.staticTexts["page.title"].frame.height
        scrollThroughGutter(list)
        XCTAssertLessThan(app.staticTexts["page.title"].frame.height, largeTitleHeight)
        XCTAssertLessThan(abs(app.staticTexts["page.title"].frame.midY - app.buttons["task.add"].frame.midY), 20)
        let expand = app.buttons["navigation.expand"]
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        XCTAssertLessThan(expand.frame.midX, app.frame.width / 3)
        XCTAssertGreaterThanOrEqual(expand.frame.width, 44)
        let collapsed = XCTAttachment(screenshot: app.screenshot())
        collapsed.name = "Compact Active header and soft scroll edge"
        collapsed.lifetime = .keepAlways
        add(collapsed)
        expand.tap()
        XCTAssertTrue(tab.waitForExistence(timeout: 3))
        app.buttons["tab.completed"].tap()
        XCTAssertTrue(app.buttons["tab.settings"].exists)
        let completedTitleHeight = app.staticTexts["page.title"].frame.height
        app.scrollViews["taskList.completed"].swipeUp()
        if !expand.exists { recordScrollDiagnostics("Completed collapse after row swipe") }
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        XCTAssertLessThan(app.staticTexts["page.title"].frame.height, completedTitleHeight)
        XCTAssertEqual(app.staticTexts["page.title"].frame.midX, app.frame.midX, accuracy: 2)
        let completed = XCTAttachment(screenshot: app.screenshot())
        completed.name = "Compact Completed header and soft scroll edge"
        completed.lifetime = .keepAlways
        add(completed)
        let completedList = app.scrollViews["taskList.completed"]
        completedList.swipeDown(velocity: .fast)
        completedList.swipeDown(velocity: .fast)
        XCTAssertEqual(app.staticTexts["page.title"].frame.height, completedTitleHeight, accuracy: 2)
        XCTAssertFalse(expand.exists)
    }

    func testRowSwipesPreserveVerticalScrollingAndHorizontalActions() {
        app.buttons["tab.completed"].tap()
        let list = app.scrollViews["taskList.completed"]
        let largeHeight = app.staticTexts["page.title"].frame.height
        // Begin inside known task text, so a gap cannot avoid gesture arbitration.
        let scrollSource = app.buttons["Task details: Send the meeting notes"]
        XCTAssertTrue(scrollSource.isHittable)
        let start = scrollSource.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -180)),
                    withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(app.buttons["navigation.expand"].waitForExistence(timeout: 3))
        XCTAssertLessThan(app.staticTexts["page.title"].frame.height, largeHeight)
        list.swipeDown(velocity: .fast)
        list.swipeDown(velocity: .fast)

        let completed = app.buttons["Task details: Set up the planning app"]
        XCTAssertTrue(completed.isHittable)
        completed.swipeLeft()
        let removal = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'task.remove.'")).firstMatch
        XCTAssertTrue(removal.waitForExistence(timeout: 3))
        XCTAssertEqual(removal.label, "Remove")
        completed.swipeRight()
        XCTAssertFalse(removal.exists)
        XCTAssertTrue(app.buttons["Actions for Set up the planning app"].exists)
        completed.tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Mark Set up the planning app active"].exists)
        completed.press(forDuration: 0.7)
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()

        if app.buttons["navigation.expand"].exists { app.buttons["navigation.expand"].tap() }
        app.buttons["tab.active"].tap()
        let active = app.buttons["Task details: Plan the week"]
        active.swipeLeft()
        XCTAssertTrue(removal.waitForExistence(timeout: 3))
        XCTAssertEqual(removal.label, "Delete")
        active.swipeRight()
        XCTAssertFalse(removal.exists)
        active.press(forDuration: 0.7)
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Complete Plan the week"].exists)
    }

    func testSettingsAndArchiveCollapseWhenContentOverflows() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["tab.settings"].tap()
        let largeTitleHeight = app.staticTexts["page.title"].frame.height
        let expandedSettings = XCTAttachment(screenshot: app.screenshot())
        expandedSettings.name = "Settings with accessibility text"
        expandedSettings.lifetime = .keepAlways
        add(expandedSettings)
        let settings = app.scrollViews["settings.scroll"]
        XCTAssertTrue(settings.waitForExistence(timeout: 3))
        settings.swipeUp()
        let expand = app.buttons["navigation.expand"]
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        XCTAssertLessThan(app.staticTexts["page.title"].frame.height, largeTitleHeight)
        XCTAssertEqual(app.staticTexts["page.title"].frame.midX, app.frame.midX, accuracy: 2)
        let settingsHeader = XCTAttachment(screenshot: app.screenshot())
        settingsHeader.name = "Compact Settings header and soft scroll edge"
        settingsHeader.lifetime = .keepAlways
        add(settingsHeader)
        expand.tap()
        app.buttons["tab.archived"].tap()
        XCTAssertTrue(app.scrollViews["archived.scroll"].exists)
        let archivedHeight = app.staticTexts["page.title"].frame.height
        app.scrollViews["archived.scroll"].swipeUp()
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        XCTAssertLessThan(app.staticTexts["page.title"].frame.height, archivedHeight)
    }

    func testSettingsPermissionRemainsReadableAtLargestTextSize() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.buttons["tab.settings"].tap()
        let settings = app.scrollViews["settings.scroll"]
        let permission = app.staticTexts["Permission"]
        // Move less than a viewport so the SE cannot skip the label between checks.
        for _ in 0..<8 {
            if permission.isHittable { break }
            let start = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            let end = settings.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(permission.isHittable)
        let section = app.staticTexts["Notifications"]
        XCTAssertLessThan(permission.frame.height, section.frame.height * 1.5,
                          "Permission must remain one complete word at the largest text size")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Readable Settings values at largest text size"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testCompletedRemovalMenusStayWithFirstThreeRowsInShortList() {
        app.terminate()
        app.launchArguments += ["-short-completed-data"]
        app.launch()
        app.buttons["tab.completed"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark ' AND label ENDSWITH ' active'"))
        XCTAssertEqual(rows.count, 3)
        for index in 0..<3 {
            let title = String(rows.element(boundBy: index).label.dropFirst("Mark ".count).dropLast(" active".count))
            app.buttons["Task details: \(title)"].swipeLeft()
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'task.remove.'")).firstMatch.tap()
            XCTAssertTrue(app.buttons["task.archiveChoice"].waitForExistence(timeout: 3))
            XCTAssertTrue(app.buttons["task.deleteChoice"].exists)
            let screenshot = XCTAttachment(screenshot: app.screenshot())
            screenshot.name = "Completed removal menu anchored to row \(index + 1)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            app.staticTexts["page.title"].tap()
            XCTAssertEqual(rows.count, 3)
        }
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'task.remove.'")).firstMatch.tap()
        app.buttons["task.archiveChoice"].tap()
        let twoRows = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 2"), object: rows)
        XCTAssertEqual(XCTWaiter.wait(for: [twoRows], timeout: 3), .completed)
        for confirm in [false, true] {
            app.buttons["Actions for Set up the planning app"].tap()
            app.buttons["Delete"].tap()
            XCTAssertTrue(app.alerts["Delete Task?"].waitForExistence(timeout: 3))
            app.alerts.buttons[confirm ? "Delete" : "Cancel"].tap()
        }
        let oneRow = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 1"), object: rows)
        XCTAssertEqual(XCTWaiter.wait(for: [oneRow], timeout: 3), .completed)
    }

    func testEveryPageUsesTheSameCompactHeaderInBothAppearances() {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        app.launch()
        for appearance in ["light", "dark"] {
            var compactHeight: CGFloat?
            app.buttons["tab.settings"].tap()
            app.buttons["appearance.\(appearance)"].tap()
            for tab in ["settings", "active", "completed", "archived"] {
                if tab != "settings" { app.buttons["tab.\(tab)"].tap() }
                let largeHeight = app.staticTexts["page.title"].frame.height
                let listID = tab == "active" || tab == "completed" ? "taskList.\(tab)" : "\(tab).scroll"
                let list = app.scrollViews[listID]
                if tab == "active" { scrollThroughGutter(list) }
                else { list.swipeUp() }
                XCTAssertLessThan(app.staticTexts["page.title"].frame.height, largeHeight)
                XCTAssertEqual(app.staticTexts["page.title"].frame.midX, app.frame.midX, accuracy: 2)
                if let compactHeight {
                    XCTAssertEqual(app.staticTexts["page.title"].frame.height, compactHeight, accuracy: 1)
                } else {
                    compactHeight = app.staticTexts["page.title"].frame.height
                }
                let screenshot = XCTAttachment(screenshot: app.screenshot())
                screenshot.name = "Shared compact \(tab) header — \(appearance)"
                screenshot.lifetime = .keepAlways
                add(screenshot)
                list.swipeDown(velocity: .fast)
                list.swipeDown(velocity: .fast)
                XCTAssertTrue(app.buttons["tab.settings"].isHittable)
            }
        }
    }

    func testTaskCompletionMovesBetweenTabs() {
        let title = "Plan the week"
        let task = app.buttons["Complete \(title)"]
        XCTAssertTrue(task.waitForExistence(timeout: 5))
        task.tap()
        app.buttons["tab.completed"].tap()
        let completed = app.buttons["Mark \(title) active"]
        XCTAssertTrue(completed.waitForExistence(timeout: 3))
        completed.tap()
        app.buttons["tab.active"].tap()
        XCTAssertTrue(task.waitForExistence(timeout: 3))
    }

    func testActiveTaskDragStillReordersWithoutCollapsingNavigation() {
        let first = app.buttons["Complete Plan the week"]
        let second = app.buttons["Complete Review the project notes"]
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertLessThan(first.frame.midY, second.frame.midY)
        let start = app.buttons["Task details: Plan the week"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = app.buttons["Task details: Review the project notes"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        start.press(forDuration: 0.55, thenDragTo: end)
        XCTAssertGreaterThan(first.frame.midY, second.frame.midY)
        XCTAssertTrue(app.buttons["tab.active"].exists)
        XCTAssertFalse(app.buttons["navigation.expand"].exists)
    }

    private func assertDisappears(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 4), .completed, file: file, line: line)
    }

    private func openCompletedDetails() {
        app.buttons["tab.completed"].tap()
        app.buttons["Actions for Set up the planning app"].tap()
        app.buttons["Edit"].tap()
        // Bring the action section completely into view on smaller phones.
        app.collectionViews.firstMatch.swipeUp()
    }

    func testArchiveAndRestoreFromCompletedTaskDetails() {
        openCompletedDetails()
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Mark Set up the planning app active"].exists)
        openCompletedDetails()
        app.buttons["Archive"].tap()
        assertDisappears(app.buttons["Mark Set up the planning app active"])
        app.buttons["tab.archived"].tap()
        let archived = app.buttons["Archived task: Set up the planning app"]
        XCTAssertTrue(archived.waitForExistence(timeout: 3))
        archived.tap()
        XCTAssertTrue(app.navigationBars["Archived Task"].waitForExistence(timeout: 3))
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Archived task details"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        app.buttons["Restore"].tap()
        assertDisappears(archived)
        app.buttons["tab.completed"].tap()
        XCTAssertTrue(app.buttons["Mark Set up the planning app active"].waitForExistence(timeout: 3))
    }

    func testPermanentDeletionRequiresConfirmationAndCanBeCancelled() {
        for appearance in ["dark", "light"] {
            app.buttons["tab.settings"].tap()
            app.buttons["appearance.\(appearance)"].tap()
            openCompletedDetails()
            app.buttons["Delete"].tap()
            let alert = app.alerts["Delete Task?"]
            XCTAssertTrue(alert.waitForExistence(timeout: 3))
            XCTAssertTrue(alert.buttons["Cancel"].isHittable)
            // Allow the system material's presentation transition to finish for visual review.
            Thread.sleep(forTimeInterval: 0.6)
            let confirmation = XCTAttachment(screenshot: app.screenshot())
            confirmation.name = "Settled native deletion confirmation — \(appearance)"
            confirmation.lifetime = .keepAlways
            add(confirmation)
            alert.buttons["Cancel"].tap()
            XCTAssertTrue(app.buttons["Mark Set up the planning app active"].exists)
        }
        openCompletedDetails()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts["Delete Task?"].waitForExistence(timeout: 3))
        app.alerts.buttons["Delete"].tap()
        assertDisappears(app.buttons["Mark Set up the planning app active"])
        app.buttons["tab.archived"].tap()
        XCTAssertFalse(app.buttons["Archived task: Set up the planning app"].exists)
    }

    func testArchivedTaskDeletionCanBeCancelledBeforeFinalConfirmation() {
        app.buttons["tab.archived"].tap()
        let task = app.buttons["Archived task: Archive sample plan 1"]
        XCTAssertTrue(task.waitForExistence(timeout: 3))
        task.tap()
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts["Delete Task?"].waitForExistence(timeout: 3))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Archived Task"].exists)
        app.buttons["Delete"].tap()
        XCTAssertTrue(app.alerts["Delete Task?"].waitForExistence(timeout: 3))
        app.alerts.buttons["Delete"].tap()
        assertDisappears(app.navigationBars["Archived Task"])
        assertDisappears(task)
    }

    func testCopyFromArchivedDetailsCreatesNewActiveTask() {
        app.buttons["tab.archived"].tap()
        app.buttons["Archived task: Archive sample plan 1"].tap()
        app.buttons["Copy"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        let title = app.textFields["task.title"]
        XCTAssertEqual(title.value as? String, "Archive sample plan 1")
        title.tap()
        title.typeText(" copy")
        let editedTitle = title.value as! String
        XCTAssertNotEqual(editedTitle, "Archive sample plan 1")
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete \(editedTitle)"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["tab.active"].isSelected)
        app.buttons["tab.archived"].tap()
        XCTAssertTrue(app.buttons["Archived task: Archive sample plan 1"].exists)
    }

    func testCancellingArchiveCopyPreservesScrolledPage() throws {
        app.buttons["tab.archived"].tap()
        let list = app.scrollViews["archived.scroll"]
        list.swipeUp()
        XCTAssertTrue(app.buttons["navigation.expand"].waitForExistence(timeout: 3))
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Archived task: '"))
        let row = try XCTUnwrap(rows.allElementsBoundByIndex.first {
            $0.isHittable && $0.frame.minY > list.frame.minY + 30 && $0.frame.maxY < list.frame.maxY - 100
        })
        let originalY = row.frame.minY
        let title = String(row.label.dropFirst("Archived task: ".count))
        app.buttons["Actions for \(title)"].tap()
        app.buttons["Copy"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        assertDisappears(app.navigationBars["New Task"])
        XCTAssertEqual(app.staticTexts["page.title"].label, "Archived")
        XCTAssertEqual(row.frame.minY, originalY, accuracy: 2)
        XCTAssertTrue(app.buttons["navigation.expand"].exists)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Archive scroll retained after cancelling Copy"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testCompletedMenuCopiesIntoNewActiveTask() {
        app.buttons["tab.completed"].tap()
        app.buttons["Actions for Set up the planning app"].tap()
        app.buttons["Copy"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.textFields["task.title"].value as? String, "Set up the planning app")
        app.buttons["task.save"].tap()
        XCTAssertTrue(app.buttons["Complete Set up the planning app"].waitForExistence(timeout: 4))
        app.buttons["tab.completed"].tap()
        XCTAssertTrue(app.buttons["Mark Set up the planning app active"].exists)
    }

    func testCancellingCompletedCopyPreservesScrolledPage() throws {
        app.buttons["tab.completed"].tap()
        let list = app.scrollViews["taskList.completed"]
        list.swipeUp()
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mark ' AND label ENDSWITH ' active'"))
        let row = try XCTUnwrap(rows.allElementsBoundByIndex.first {
            $0.isHittable && $0.frame.minY > list.frame.minY + 30 && $0.frame.maxY < list.frame.maxY - 100
        })
        let originalY = row.frame.minY
        let title = String(row.label.dropFirst("Mark ".count).dropLast(" active".count))
        app.buttons["Actions for \(title)"].tap()
        app.buttons["Copy"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        assertDisappears(app.navigationBars["New Task"])
        XCTAssertEqual(app.staticTexts["page.title"].label, "Completed")
        XCTAssertEqual(row.frame.minY, originalY, accuracy: 2)
        XCTAssertTrue(app.buttons["navigation.expand"].exists)
    }

    func testNavigationPreferencePersistsAndKeepsBarExpandedWhileHeadingCompacts() {
        app.buttons["tab.settings"].tap()
        let toggle = app.switches["settings.keepNavigationExpanded"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 3))
        toggle.tap()
        let haptics = app.switches["settings.hapticFeedback"]
        XCTAssertEqual(haptics.value as? String, "1")
        haptics.tap()
        app.terminate()
        app.launch()
        app.buttons["tab.completed"].tap()
        let initialHeight = app.staticTexts["page.title"].frame.height
        app.scrollViews["taskList.completed"].swipeUp()
        if app.staticTexts["page.title"].frame.height >= initialHeight { recordScrollDiagnostics("Completed compact heading after row swipe") }
        XCTAssertTrue(app.buttons["tab.settings"].exists)
        XCTAssertFalse(app.buttons["navigation.expand"].exists)
        XCTAssertLessThan(app.staticTexts["page.title"].frame.height, initialHeight)
        app.buttons["tab.settings"].tap()
        XCTAssertEqual(toggle.value as? String, "1")
        XCTAssertEqual(haptics.value as? String, "0")
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Condensed Settings — dark"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        toggle.tap()
    }

    private func recordScrollDiagnostics(_ name: String) {
        let snapshot = XCTAttachment(screenshot: app.screenshot())
        snapshot.name = name
        snapshot.lifetime = .keepAlways
        add(snapshot)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "\(name) hierarchy"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    func testMoveFeedbackIsBriefAndDoesNotMoveThePageHeaderOrNavigation() throws {
        app.buttons["tab.completed"].tap()
        let header = app.staticTexts["page.title"].frame
        let navigation = app.otherElements["navigation.bar"].frame
        app.buttons["Actions for Set up the planning app"].tap()
        app.buttons["Archive"].tap()
        let feedback = app.buttons["task.feedback"]
        XCTAssertTrue(feedback.waitForExistence(timeout: 2))
        // Compare all three frames while the same transient message is on screen.
        let screen = try app.snapshot()
        func element(_ identifier: String, in snapshot: XCUIElementSnapshot) -> XCUIElementSnapshot? {
            if snapshot.identifier == identifier { return snapshot }
            return snapshot.children.lazy.compactMap { element(identifier, in: $0) }.first
        }
        let message = try XCTUnwrap(element("task.feedback", in: screen))
        XCTAssertEqual(message.label, "Moved to Archived")
        XCTAssertGreaterThan(message.frame.minY, screen.frame.height / 2)
        XCTAssertEqual(try XCTUnwrap(element("page.title", in: screen)).frame.minY, header.minY, accuracy: 1)
        XCTAssertEqual(try XCTUnwrap(element("navigation.bar", in: screen)).frame.minY, navigation.minY, accuracy: 1)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Short status message above stable navigation"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        assertDisappears(feedback)
    }

    func testTaskDetailsAndCreationRemainAvailable() {
        app.buttons["Actions for Plan the week"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
        app.buttons["Add task"].tap()
        XCTAssertTrue(app.navigationBars["New Task"].waitForExistence(timeout: 3))
    }
}

extension NavigationUITests {
    func testActiveSwipeScrollsAndReturningToTabKeepsPlace() {
        let first = app.buttons["Task details: Plan the week"]
        let second = app.buttons["Task details: Review the project notes"]
        let start = second.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.03, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)),
                    withVelocity: .fast, thenHoldForDuration: 0)
        let expand = app.buttons["navigation.expand"]
        XCTAssertTrue(expand.waitForExistence(timeout: 3))
        expand.tap()
        let list = app.scrollViews["taskList.active"]
        let visible = list.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Task details:'")).allElementsBoundByIndex
            .first { $0.isHittable && $0.frame.midY > list.frame.minY + 70 }
        guard let visible else { return XCTFail("Expected a visible task to bookmark") }
        let label = visible.label
        let y = visible.frame.midY
        app.buttons["tab.completed"].tap()
        app.buttons["tab.active"].tap()
        XCTAssertEqual(app.buttons[label].frame.midY, y, accuracy: 8)
        list.swipeDown(velocity: .fast)
        list.swipeDown(velocity: .fast)
        XCTAssertLessThan(first.frame.midY, second.frame.midY)
    }

    func testReminderOpensCompletedTaskAfterDirtyDraftCloses() {
        app.terminate()
        app.launchEnvironment["PLANNING_TEST_BACKGROUND_REMINDER_ID"] = "e98338db-39bc-51a8-9ffe-42894f82ea94"
        app.launch()
        app.buttons["task.add"].tap()
        let title = app.textFields["task.title"]
        title.tap()
        title.typeText("Unfinished draft")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertEqual(title.value as? String, "Unfinished draft")
        app.buttons["Cancel"].tap()
        app.buttons["Keep Editing"].tap()
        XCTAssertEqual(title.value as? String, "Unfinished draft")
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        XCTAssertTrue(app.navigationBars["Task Details"].waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Set up the planning app")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["tab.completed"].isSelected)
    }

    func testNewlyEnabledReminderOffersSettingsAndRequiresSave() {
        app.terminate()
        app.launchArguments.append("-test-notifications-denied")
        app.launch()
        app.buttons["Task details: Plan the week"].tap()
        let toggle = app.switches["reminder.enabled"]
        if !toggle.isHittable { app.swipeUp() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let settings = app.buttons["Open Settings"]
        for _ in 0..<3 where !settings.isHittable { app.swipeUp() }
        XCTAssertTrue(settings.isHittable)
        XCTAssertTrue(app.staticTexts["reminder.saveHint"].exists)
        XCTAssertFalse(app.buttons["Retry"].exists)
    }

    func testTaskDraftSurvivesAttemptedSwipeDismissal() {
        app.buttons["task.add"].tap()
        let field = app.textFields["task.title"]
        field.tap()
        field.typeText("Keep this draft")
        app.buttons["keyboard.dismiss"].tap()
        XCTAssertEqual(app.textViews["task.description"].label, "Description")
        let bar = app.navigationBars["New Task"]
        let start = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: app.frame.midX, dy: bar.frame.minY + 4))
        start.press(forDuration: 0.12, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)),
                    withVelocity: .slow, thenHoldForDuration: 0.1)
        app.buttons["Keep Editing"].tap()
        XCTAssertEqual(field.value as? String, "Keep this draft")
        app.buttons["Cancel"].tap()
        app.buttons["Discard Changes"].tap()
        assertDisappears(app.navigationBars["New Task"])
        XCTAssertTrue(app.buttons["task.add"].isHittable)
    }
}
