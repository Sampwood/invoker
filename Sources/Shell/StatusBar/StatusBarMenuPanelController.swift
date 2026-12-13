import AppKit
import SwiftUI

@MainActor
final class StatusBarMenuPanelController {
    private let translationAction: () -> Void
    private let clipboardHistoryAction: () -> Void
    private let displayAwakeAction: () -> Void
    private let settingsAction: () -> Void
    private let checkForUpdatesAction: () -> Void
    private var panel: NSPanel?
    private weak var statusAnchor: StatusBarIconAnchor?
    private var localEventMonitor: Any?
    private var globalEventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(
        translationAction: @escaping () -> Void,
        clipboardHistoryAction: @escaping () -> Void,
        displayAwakeAction: @escaping () -> Void,
        settingsAction: @escaping () -> Void,
        checkForUpdatesAction: @escaping () -> Void
    ) {
        self.translationAction = translationAction
        self.clipboardHistoryAction = clipboardHistoryAction
        self.displayAwakeAction = displayAwakeAction
        self.settingsAction = settingsAction
        self.checkForUpdatesAction = checkForUpdatesAction
    }

    var isShown: Bool {
        panel?.isVisible == true
    }

    func toggle(relativeTo anchor: StatusBarIconAnchor, isDisplayAwake: Bool) {
        if isShown {
            close()
        } else {
            show(relativeTo: anchor, isDisplayAwake: isDisplayAwake)
        }
    }

    private func show(relativeTo anchor: StatusBarIconAnchor, isDisplayAwake: Bool) {
        let panel = panel ?? makePanel()
        self.panel = panel

        let menuView = makeMenuView(isDisplayAwake: isDisplayAwake)
        if let hostingView = panel.contentView as? NSHostingView<StatusBarMenuView> {
            hostingView.rootView = menuView
        } else {
            panel.contentView = NSHostingView(rootView: menuView)
        }

        let origin = presentationOrigin(relativeTo: anchor)
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        statusAnchor = anchor
        anchor.button?.state = .on
        installDismissHandlers()
    }

    func close() {
        panel?.orderOut(nil)
        statusAnchor?.button?.state = .off
        statusAnchor = nil
        removeDismissHandlers()
    }

    private func makePanel() -> NSPanel {
        let size = NSSize(
            width: StatusBarMenuMetrics.windowWidth,
            height: StatusBarMenuMetrics.windowHeight
        )
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        return panel
    }

    private func makeMenuView(isDisplayAwake: Bool) -> StatusBarMenuView {
        StatusBarMenuView(
            translationAction: { [weak self] in
                self?.close()
                self?.translationAction()
            },
            clipboardHistoryAction: { [weak self] in
                self?.close()
                self?.clipboardHistoryAction()
            },
            isDisplayAwake: isDisplayAwake,
            displayAwakeAction: { [weak self] in
                self?.close()
                self?.displayAwakeAction()
            },
            settingsAction: { [weak self] in
                self?.close()
                self?.settingsAction()
            },
            checkForUpdatesAction: { [weak self] in
                self?.close()
                self?.checkForUpdatesAction()
            },
            quitAction: { [weak self] in
                self?.close()
                NSApp.terminate(nil)
            }
        )
    }

    private func presentationOrigin(relativeTo anchor: StatusBarIconAnchor) -> CGPoint {
        guard let buttonRectOnScreen = anchor.popoverRect, let window = anchor.button?.window else {
            return .zero
        }

        let screenFrame = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero

        let preferredBodyX = buttonRectOnScreen.minX
        let minX = screenFrame.minX + CalendarPopoverPresentationGeometry.horizontalMargin
        let maxX = max(
            minX,
            screenFrame.maxX - StatusBarMenuMetrics.bodyWidth - CalendarPopoverPresentationGeometry.horizontalMargin
        )
        let bodyX = min(max(preferredBodyX, minX), maxX)
        let x = bodyX - StatusBarMenuMetrics.shadowPadding
        let y = buttonRectOnScreen.minY
            - StatusBarMenuMetrics.bodyHeight
            - CalendarPopoverPresentationGeometry.verticalOffset
            - StatusBarMenuMetrics.shadowPadding

        return CGPoint(x: x, y: y)
    }

    private func installDismissHandlers() {
        removeDismissHandlers()

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, event.window !== self.panel else {
                return event
            }

            self.close()
            return event
        }

        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.close()
            }
        }

        resignActiveObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: NSApp,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.close()
            }
        }
    }

    private func removeDismissHandlers() {
        if let localEventMonitor {
            NSEvent.removeMonitor(localEventMonitor)
            self.localEventMonitor = nil
        }

        if let globalEventMonitor {
            NSEvent.removeMonitor(globalEventMonitor)
            self.globalEventMonitor = nil
        }

        if let resignActiveObserver {
            NotificationCenter.default.removeObserver(resignActiveObserver)
            self.resignActiveObserver = nil
        }
    }
}
