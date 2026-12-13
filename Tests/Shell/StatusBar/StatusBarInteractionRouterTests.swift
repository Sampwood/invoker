import AppKit
import XCTest
@testable import Invoker

final class StatusBarInteractionRouterTests: XCTestCase {
    func testLeftMouseUpTogglesCalendar() {
        XCTAssertEqual(StatusBarInteractionRouter.action(for: .leftMouseUp, overDeer: false), .toggleCalendar)
    }

    func testRightMouseUpShowsMenuOnEitherIcon() {
        XCTAssertEqual(StatusBarInteractionRouter.action(for: .rightMouseUp, overDeer: false), .showMenu)
        XCTAssertEqual(StatusBarInteractionRouter.action(for: .rightMouseUp, overDeer: true), .showMenu)
    }

    func testDeerOpensMonitorOnlyOnLeftMouseUp() {
        XCTAssertEqual(StatusBarInteractionRouter.action(for: .leftMouseUp, overDeer: true), .toggleSystemMonitor)
        XCTAssertEqual(StatusBarInteractionRouter.action(for: .leftMouseDown, overDeer: true), .ignore)
    }

    func testKeyboardAndAccessibilityActivationOpenMenuRegardlessOfPointerPosition() {
        for eventType: NSEvent.EventType? in [nil, .keyDown, .keyUp] {
            XCTAssertEqual(StatusBarInteractionRouter.action(for: eventType, overDeer: false), .showAccessibilityMenu)
            XCTAssertEqual(StatusBarInteractionRouter.action(for: eventType, overDeer: true), .showAccessibilityMenu)
        }
    }

    func testContextMenuListsApplicationCommands() {
        XCTAssertEqual(
            StatusBarMenuContent.items.map(\.title),
            ["翻译...", "剪贴板历史", "屏幕常亮", "设置...", "检查更新...", "退出 Invoker"]
        )
    }

    func testContextMenuUsesCompactSystemLikePanelMetrics() {
        XCTAssertEqual(StatusBarMenuMetrics.bodyColorName, "nearWhite")
        XCTAssertLessThanOrEqual(StatusBarMenuMetrics.bodyWidth, 132)
        XCTAssertEqual(
            StatusBarMenuMetrics.bodyHeight,
            StatusBarMenuMetrics.bodyVerticalPadding * 2
                + StatusBarMenuMetrics.rowHeight * CGFloat(StatusBarMenuContent.items.count)
        )
        XCTAssertLessThanOrEqual(StatusBarMenuMetrics.rowHeight, 28)
        XCTAssertLessThanOrEqual(StatusBarMenuMetrics.textFontSize, 13)
        XCTAssertLessThanOrEqual(StatusBarMenuMetrics.bodyBorderOpacity, 0.16)
        XCTAssertGreaterThan(StatusBarMenuMetrics.shadowRadius, CalendarPopoverMetrics.shadowRadius)
        XCTAssertGreaterThanOrEqual(
            StatusBarMenuMetrics.shadowPadding,
            StatusBarMenuMetrics.shadowRadius + StatusBarMenuMetrics.shadowYOffset + 6
        )
    }

    func testOtherEventsAreIgnored() {
        XCTAssertEqual(StatusBarInteractionRouter.action(for: .leftMouseDown, overDeer: false), .ignore)
    }

    func testPopoverGeometryKeepsArrowAlignedWhenPanelIsClampedToRightEdge() {
        let layout = CalendarPopoverPresentationGeometry.layout(
            buttonRectOnScreen: CGRect(x: 1450, y: 900, width: 28, height: 22),
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            panelSize: CGSize(width: CalendarPopoverMetrics.windowWidth, height: CalendarPopoverMetrics.windowHeight)
        )

        XCTAssertEqual(layout.origin.x, 1326 - CalendarPopoverMetrics.shadowPadding, accuracy: 0.001)
        XCTAssertEqual(layout.arrowCenterX, 138, accuracy: 0.001)
    }

    func testMonitorPopoverUsesItsOwnSizeOnTheClickedDisplay() {
        let screen = CGRect(x: -1440, y: 180, width: 1440, height: 870)
        let size = CGSize(width: 520, height: 400)
        // The button is in the middle, near the left edge, then near the right edge.
        for (buttonX, expectedX) in [(-800.0, -1048.0), (-1420.0, -1434.0), (-50.0, -526.0)] {
            let button = CGRect(x: buttonX, y: screen.maxY, width: 24, height: 24)
            let layout = CalendarPopoverPresentationGeometry.layout(
                buttonRectOnScreen: button, screenFrame: screen, panelSize: size,
                shadowPadding: 0, arrowHorizontalMargin: 23
            )
            XCTAssertEqual(layout.origin.x, expectedX, accuracy: 0.001)
            XCTAssertEqual(layout.origin.y + size.height, button.minY - 4, accuracy: 0.001)
            XCTAssertEqual(layout.origin.x + layout.arrowCenterX, button.midX, accuracy: 0.001)
        }
    }
}
