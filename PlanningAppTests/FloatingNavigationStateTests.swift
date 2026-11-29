import XCTest
@testable import PlanningApp

final class FloatingNavigationStateTests: XCTestCase {
    func testNavigationFramesRemainValidDuringTransientWidthProposals() {
        for width: CGFloat in [0, 1, 17, 18, -1, .nan, .infinity, -.infinity] {
            let layout = FloatingNavigationLayout(containerWidth: width)
            XCTAssertTrue(layout.containerWidth.isFinite, "Container width: \(width)")
            XCTAssertGreaterThanOrEqual(layout.containerWidth, 0)
            XCTAssertTrue(layout.selectionWidth.isFinite, "Selection width: \(width)")
            XCTAssertGreaterThanOrEqual(layout.selectionWidth, 0)
            for tab in PlanningTab.allCases {
                let offset = layout.selectionOffset(for: tab)
                XCTAssertTrue(offset.isFinite)
                XCTAssertGreaterThanOrEqual(offset, 0)
                XCTAssertLessThanOrEqual(offset + layout.selectionWidth, layout.containerWidth)
            }
        }
    }

    func testNavigationLayoutPreservesNormalTabSizesAndOffsets() {
        let layout = FloatingNavigationLayout(containerWidth: 343)
        XCTAssertEqual(layout.containerWidth, 343)
        XCTAssertEqual(layout.selectionWidth, 81.25)
        XCTAssertEqual(PlanningTab.allCases.map { layout.selectionOffset(for: $0) }, [6, 89.25, 172.5, 255.75])
    }

    func testNavigationStartsExpanded() {
        XCTAssertFalse(FloatingNavigationState().isCollapsed)
    }

    func testDownwardScrollingCollapsesAfterThreshold() {
        var state = FloatingNavigationState()
        state.updateScrollOffset(0)
        state.updateScrollOffset(20)
        XCTAssertFalse(state.isCollapsed)
        state.updateScrollOffset(36)
        XCTAssertTrue(state.isCollapsed)
    }

    func testSmallScrollJitterDoesNotCollapseNavigation() {
        var state = FloatingNavigationState()
        [0, 6, 3, 8, 4, 9, 2].forEach { state.updateScrollOffset($0) }
        XCTAssertFalse(state.isCollapsed)
    }

    func testTopOverscrollDoesNotCountAsDownwardScrolling() {
        var state = FloatingNavigationState()
        [0, -70, -10, 0].forEach { state.updateScrollOffset($0) }
        XCTAssertFalse(state.isCollapsed)
    }

    func testFirstMeasurementEstablishesBaselineWithoutCollapsing() {
        var state = FloatingNavigationState()
        state.updateScrollOffset(300)
        XCTAssertFalse(state.isCollapsed)
        state.updateScrollOffset(336)
        XCTAssertTrue(state.isCollapsed)
    }

    func testReturningToTopRevealsNavigation() {
        var state = FloatingNavigationState()
        [0, 80, 10].forEach { state.updateScrollOffset($0) }
        XCTAssertTrue(state.isCollapsed)
        state.updateScrollOffset(0)
        XCTAssertFalse(state.isCollapsed)
    }

    func testExplicitExpansionRequiresFreshDownwardProgress() {
        var state = FloatingNavigationState()
        [0, 100].forEach { state.updateScrollOffset($0) }
        state.expand()
        state.updateScrollOffset(100)
        state.updateScrollOffset(110)
        XCTAssertFalse(state.isCollapsed)
        state.updateScrollOffset(136)
        XCTAssertTrue(state.isCollapsed)
    }

    func testUpwardScrollingEstablishesNewDownwardStartingPoint() {
        var state = FloatingNavigationState()
        state.updateScrollOffset(200)
        state.updateScrollOffset(170)
        state.updateScrollOffset(205)
        XCTAssertFalse(state.isCollapsed)
        state.updateScrollOffset(206)
        XCTAssertTrue(state.isCollapsed)
    }

    func testResetExpandsNavigationAndClearsPreviousScrollPosition() {
        var state = FloatingNavigationState()
        [0, 100].forEach { state.updateScrollOffset($0) }
        state.reset()
        state.updateScrollOffset(300)
        XCTAssertFalse(state.isCollapsed)
        state.updateScrollOffset(336)
        XCTAssertTrue(state.isCollapsed)
    }

    func testNonfiniteMeasurementsAreIgnored() {
        var state = FloatingNavigationState()
        [0, .nan, .infinity, -.infinity, 20].forEach { state.updateScrollOffset($0) }
        XCTAssertFalse(state.isCollapsed)
        state.updateScrollOffset(36)
        XCTAssertTrue(state.isCollapsed)
    }

    func testTabOrderMatchesNavigationDestinations() {
        XCTAssertEqual(PlanningTab.allCases, [.active, .completed, .archived, .settings])
        XCTAssertEqual(PlanningTab.settings.systemImage, "gearshape")
    }

    @MainActor
    func testControllerPublishesOnlyVisibleCollapseChanges() {
        let controller = FloatingNavigationController()
        var states: [Bool] = []
        let subscription = controller.$isCollapsed.sink { states.append($0) }

        for offset in 0...1_000 {
            controller.updateScrollOffset(CGFloat(offset))
        }
        XCTAssertEqual(states, [false, true])

        controller.expand()
        controller.updateScrollOffset(1_000)
        controller.updateScrollOffset(1_035)
        XCTAssertEqual(states, [false, true, false])
        controller.updateScrollOffset(1_036)
        controller.reset()
        controller.reset()
        XCTAssertEqual(states, [false, true, false, true, false])
        withExtendedLifetime(subscription) {}
    }

    @MainActor
    func testHeadingCompactsOnScrollAndExpandsOnlyNearTheTop() {
        let controller = FloatingNavigationController()
        XCTAssertFalse(controller.isHeaderCompact)
        controller.updateScrollOffset(0)
        controller.updateScrollOffset(20)
        XCTAssertFalse(controller.isHeaderCompact)
        controller.updateScrollOffset(36)
        XCTAssertTrue(controller.isHeaderCompact)
        controller.expand()
        XCTAssertTrue(controller.isHeaderCompact)
        controller.updateScrollOffset(10)
        XCTAssertTrue(controller.isHeaderCompact)
        controller.updateScrollOffset(4)
        XCTAssertFalse(controller.isHeaderCompact)
    }

    @MainActor
    func testHeadingPublishesOnlyThresholdChangesAndResetsWithTab() {
        let controller = FloatingNavigationController()
        var states: [Bool] = []
        let subscription = controller.$isHeaderCompact.sink { states.append($0) }
        for offset in 0...1_000 {
            controller.updateScrollOffset(CGFloat(offset))
        }
        controller.updateScrollOffset(.nan)
        controller.updateScrollOffset(.infinity)
        XCTAssertEqual(states, [false, true])
        controller.reset()
        controller.reset()
        XCTAssertEqual(states, [false, true, false])
        withExtendedLifetime(subscription) {}
    }

}
