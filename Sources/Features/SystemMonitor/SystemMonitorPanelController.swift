import AppKit
import SwiftUI

@MainActor
final class SystemMonitorPanelController {
    private let viewModel: SystemMonitorViewModel
    private weak var toggleAnchor: StatusBarIconAnchor?
    private weak var presentedFrom: StatusBarIconAnchor?
    private var panel: NSPanel?
    private lazy var contentView = NSHostingView(rootView: SystemMonitorView(
        viewModel: viewModel,
        openCachesAction: { [weak self] in self?.openCachesDirectory() }
    ))
    private var localEventMonitor: Any?
    private var globalEventMonitor: Any?
    private var resignActiveObserver: NSObjectProtocol?

    init(cpuSampler: CPUUsageSampler, toggleAnchor: StatusBarIconAnchor?) {
        viewModel = SystemMonitorViewModel(cpuSampler: cpuSampler)
        self.toggleAnchor = toggleAnchor
    }

    func refreshIfVisible() {
        if isShown { viewModel.refresh() }
    }

    var isShown: Bool {
        panel?.isVisible == true
    }

    func toggle(relativeTo anchor: StatusBarIconAnchor?) {
        if isShown {
            close()
        } else {
            show(relativeTo: anchor)
        }
    }

    func close() {
        panel?.orderOut(nil)
        presentedFrom?.button?.state = .off
        presentedFrom = nil
        removeDismissHandlers()
    }

    private func show(relativeTo anchor: StatusBarIconAnchor?) {
        let panel = panel ?? makePanel()
        self.panel = panel
        viewModel.refresh()
        if let anchor, let rect = anchor.popoverRect, let screen = anchor.button?.window?.screen {
            presentedFrom = anchor
            let layout = CalendarPopoverPresentationGeometry.layout(
                buttonRectOnScreen: rect,
                screenFrame: screen.visibleFrame,
                panelSize: panel.frame.size,
                shadowPadding: 0,
                arrowHorizontalMargin: SystemMonitorView.cornerRadius + CalendarPopoverMetrics.arrowWidth / 2
            )
            contentView.rootView.arrowCenterX = layout.arrowCenterX
            panel.setFrameOrigin(layout.origin)
            anchor.button?.state = .on
        } else {
            contentView.rootView.arrowCenterX = nil
            panel.setFrameOrigin(centeredPresentationOrigin(for: panel.frame.size))
        }
        panel.invalidateShadow()
        panel.orderFrontRegardless()
        installDismissHandlers()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: contentView.fittingSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.contentView = contentView
        return panel
    }

    private func openCachesDirectory() {
        guard let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func centeredPresentationOrigin(for panelSize: NSSize) -> CGPoint {
        let screenFrame = NSScreen.main?.visibleFrame ?? .zero
        return CGPoint(
            x: screenFrame.midX - panelSize.width / 2,
            y: screenFrame.midY - panelSize.height / 2
        )
    }

    private func installDismissHandlers() {
        removeDismissHandlers()

        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, event.window !== self.panel, !self.isToggleClick(event) else {
                return event
            }
            self.close()
            return event
        }

        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, !self.isToggleClick(event) else { return }
            self.close()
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

    private func isToggleClick(_ event: NSEvent) -> Bool {
        guard event.type == .leftMouseDown, let buttonRect = toggleAnchor?.screenRect else { return false }
        let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        return buttonRect.contains(point)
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
