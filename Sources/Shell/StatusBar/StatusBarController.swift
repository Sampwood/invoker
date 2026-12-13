import AppKit
import IOKit.pwr_mgt

@MainActor
final class StatusBarIconAnchor: NSObject, NSViewToolTipOwner {
    weak var button: NSStatusBarButton?
    private let edge: CGRectEdge
    var toolTip: String

    init(edge: CGRectEdge, toolTip: String) {
        self.edge = edge
        self.toolTip = toolTip
        super.init()
    }

    var frame: NSRect {
        guard let bounds = button?.bounds else { return .zero }
        return bounds.divided(atDistance: bounds.width / 2, from: edge).slice
    }

    var screenRect: NSRect? {
        guard let button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(frame, to: nil))
    }

    var popoverRect: NSRect? {
        guard let screenRect else { return nil }
        let iconWidth = screenRect.width - CalendarStatusIconMetrics.iconSpacing / 2
        return screenRect.divided(atDistance: iconWidth, from: edge).slice
    }

    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint,
              userData: UnsafeMutableRawPointer?) -> String { toolTip }
}

@MainActor
final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private let calendarIcon = StatusBarIconAnchor(edge: .minXEdge, toolTip: "Invoker Calendar")
    private let cpuIcon = StatusBarIconAnchor(edge: .maxXEdge, toolTip: "CPU 正在采样")
    private let cpuSampler = CPUUsageSampler()
    private var displayAwakeAssertionID: IOPMAssertionID?
    private var deerFrame = CPUDeerIcon.frames[CPUDeerGait.waiting.rawValue][0]
    private var statusImages: [NSImage: NSImage] = [:]
    private lazy var deerAnimator = CPUDeerAnimator { [weak self] frame in
        guard let self else { return }
        deerFrame = frame
        statusItem.button?.image = statusImages[frame]
    }
    private let popoverController: CalendarPopoverPanelController
    private let clipboardHistoryStore: ClipboardHistoryStore
    private let clipboardHistorySettings: ClipboardHistorySettingsStore
    private let clipboardPasteExecutor: ClipboardPasteExecutor
    private let translationSettings: TranslationSettingsStore
    private let translationViewModel: TranslationViewModel
    private let selectedTextReader: SelectedTextReading
    private let updateChecker = UpdateChecker()
    private lazy var launcherRegistry = LauncherCommandRegistry(commands: [
        LauncherCommand(
            id: "translation.manual",
            title: "翻译输入内容",
            subtitle: "打开翻译面板，输入要翻译的文字",
            keywords: ["翻译", "translate", "translation", "AI", "DeepL"],
            systemImage: "character.bubble",
            shortcut: nil,
            action: { [weak self] in
                self?.showManualTranslation()
            }
        ),
        LauncherCommand(
            id: "translation.selection",
            title: "翻译选中文本",
            subtitle: "读取当前应用中的选中文本并翻译",
            keywords: ["翻译", "selected text", "selection"],
            systemImage: "text.viewfinder",
            shortcut: "⌥F",
            action: { [weak self] in
                self?.translateSelectedText()
            }
        ),
        LauncherCommand(
            id: "clipboard.history",
            title: "剪贴板历史",
            subtitle: "搜索并粘贴最近复制的内容",
            keywords: ["剪贴板", "clipboard", "paste", "复制"],
            systemImage: "clipboard",
            shortcut: "⇧⌘V",
            action: { [weak self] in
                self?.showClipboardHistory()
            }
        ),
        LauncherCommand(
            id: "system.monitor",
            title: "系统监控",
            subtitle: "查看 CPU、内存、磁盘和运行时间",
            keywords: ["系统", "监控", "system", "monitor", "CPU", "memory", "disk"],
            systemImage: "waveform.path.ecg",
            shortcut: nil,
            action: { [weak self] in
                self?.toggleSystemMonitor()
            }
        ),
        LauncherCommand(
            id: "calendar.open",
            title: "打开日历",
            subtitle: "查看当前月份和日期",
            keywords: ["日历", "calendar", "date", "日期"],
            systemImage: "calendar",
            shortcut: nil,
            action: { [weak self] in
                self?.showCalendarFromLauncher()
            }
        ),
        LauncherCommand(
            id: "settings.open",
            title: "Invoker 设置",
            subtitle: "配置翻译、剪贴板和应用选项",
            keywords: ["设置", "settings", "preferences", "配置"],
            systemImage: "gearshape",
            shortcut: nil,
            action: { [weak self] in
                self?.showTranslationSettings()
            }
        ),
        LauncherCommand(
            id: "updates.check",
            title: "检查更新",
            subtitle: "检查 Invoker 是否有新版本",
            keywords: ["更新", "update", "version"],
            systemImage: "arrow.clockwise",
            shortcut: nil,
            action: { [weak self] in
                self?.updateChecker.checkForUpdates()
            }
        ),
        LauncherCommand(
            id: "app.quit",
            title: "退出 Invoker",
            subtitle: "关闭菜单栏应用",
            keywords: ["退出", "quit", "close"],
            systemImage: "power",
            shortcut: "⌘Q",
            action: {
                NSApp.terminate(nil)
            }
        )
    ])
    private lazy var launcherPanelController = LauncherPanelController(
        viewModel: LauncherSearchViewModel(
            registry: launcherRegistry,
            exchangeRateKeys: translationSettings.$twelveDataAPIKey
        )
    )
    private lazy var settingsWindowController = SettingsWindowController(
        translationSettings: translationSettings,
        clipboardSettings: clipboardHistorySettings,
        clipboardHistoryStore: clipboardHistoryStore
    )
    private lazy var translationPanelController = TranslationPanelController(
        viewModel: translationViewModel,
        openSettingsAction: { [weak self] in
            self?.showTranslationSettings()
        },
        openAccessibilitySettingsAction: { [weak self] in
            self?.selectedTextReader.openAccessibilitySettings()
        }
    )
    private lazy var translationHotKeyController = GlobalHotKeyController(
        configuration: .selectionTranslation
    ) { [weak self] in
        self?.translateSelectedText()
    }
    private lazy var clipboardHistoryHotKeyController = GlobalHotKeyController(
        configuration: .clipboardHistory
    ) { [weak self] in
        self?.showClipboardHistory()
    }
    private lazy var launcherHotKeyController = GlobalHotKeyController(
        configuration: .launcher
    ) { [weak self] in
        self?.showLauncher()
    }
    private lazy var clipboardHistoryPanelController = ClipboardHistoryPanelController(
        store: clipboardHistoryStore
    ) { [weak self] item in
        self?.pasteClipboardHistoryItem(item)
    }
    private lazy var systemMonitorPanelController = SystemMonitorPanelController(
        cpuSampler: cpuSampler, anchor: cpuIcon
    )
    private lazy var menuController = StatusBarMenuPanelController(
        translationAction: { [weak self] in
            self?.showManualTranslation()
        },
        clipboardHistoryAction: { [weak self] in
            self?.showClipboardHistory()
        },
        displayAwakeAction: { [weak self] in
            self?.toggleDisplayAwake()
        },
        settingsAction: { [weak self] in
            self?.showTranslationSettings()
        },
        checkForUpdatesAction: { [weak self] in
            self?.updateChecker.checkForUpdates()
        }
    )

    override convenience init() {
        let translationSettings = TranslationSettingsStore()
        self.init(
            translationSettings: translationSettings,
            translationProviderRegistry: TranslationProviderRegistry(settings: translationSettings),
            selectedTextReader: AccessibilitySelectedTextReader()
        )
    }

    init(
        translationSettings: TranslationSettingsStore,
        translationProviderRegistry: TranslationProviderResolving,
        selectedTextReader: SelectedTextReading
    ) {
        statusItem = NSStatusBar.system.statusItem(withLength: CalendarStatusIconMetrics.groupedWidth)
        popoverController = CalendarPopoverPanelController()
        let clipboardHistorySettings = ClipboardHistorySettingsStore()
        self.clipboardHistorySettings = clipboardHistorySettings
        clipboardHistoryStore = ClipboardHistoryStore(settings: clipboardHistorySettings)
        clipboardPasteExecutor = ClipboardPasteExecutor()
        self.translationSettings = translationSettings
        translationViewModel = TranslationViewModel(
            settings: translationSettings,
            providerRegistry: translationProviderRegistry
        )
        self.selectedTextReader = selectedTextReader
        super.init()

        configureStatusItem()
        cpuSampler.onSample = { [weak self] usage in
            guard let self else { return }
            deerAnimator.update(usage: usage)
            let reading = cpuSampler.latestUsage.map { "CPU \(Int(($0 * 100).rounded()))%" } ?? "CPU 正在采样"
            cpuIcon.toolTip = reading
            statusItem.button?.setAccessibilityValue(reading)
            systemMonitorPanelController.refreshIfVisible()
        }
        cpuSampler.start()
        monitorStatusIconDateChanges()
        registerHotKey(translationHotKeyController, configuration: .selectionTranslation)
        registerHotKey(clipboardHistoryHotKeyController, configuration: .clipboardHistory)
        registerHotKey(launcherHotKeyController, configuration: .launcher)
        clipboardHistoryStore.startMonitoring()
    }

    func stopMonitoring() {
        _ = releaseDisplayAwakeAssertion()
        cpuSampler.stop()
        clipboardHistoryStore.stopMonitoring()
    }

    private func acquireDisplayAwakeAssertion() -> IOReturn {
        guard displayAwakeAssertionID == nil else { return kIOReturnSuccess }

        var assertionID = IOPMAssertionID(kIOPMNullAssertionID)
        // The SDK's CFSTR assertion type macro is unavailable in Swift.
        let result = IOPMAssertionCreateWithName(
            "PreventUserIdleDisplaySleep" as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Invoker: Keep Display Awake" as CFString,
            &assertionID
        )
        if result == kIOReturnSuccess {
            displayAwakeAssertionID = assertionID
        }
        return result
    }

    private func releaseDisplayAwakeAssertion() -> IOReturn {
        guard let assertionID = displayAwakeAssertionID else { return kIOReturnSuccess }

        let result = IOPMAssertionRelease(assertionID)
        if result == kIOReturnSuccess {
            displayAwakeAssertionID = nil
        }
        return result
    }

    @objc private func toggleDisplayAwake() {
        let wasEnabled = displayAwakeAssertionID != nil
        let result = wasEnabled ? releaseDisplayAwakeAssertion() : acquireDisplayAwakeAssertion()
        guard result != kIOReturnSuccess else { return }

        let alert = NSAlert()
        alert.messageText = wasEnabled ? "无法关闭屏幕常亮" : "无法开启屏幕常亮"
        alert.informativeText = "macOS 未能更新常亮状态。请稍后重试。"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")
        NSApp.activate()
        alert.runModal()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else {
            return
        }

        calendarIcon.button = button
        cpuIcon.button = button
        button.setAccessibilityLabel("Invoker，日历与系统监控")
        button.setAccessibilityValue(cpuIcon.toolTip)
        button.setAccessibilityHelp("按下后选择日历、系统监控或屏幕常亮")
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusIcon()
        NotificationCenter.default.addObserver(self, selector: #selector(updateIconRegions(_:)),
                                               name: NSView.frameDidChangeNotification, object: button)
        button.postsFrameChangedNotifications = true
        updateIconRegions()
    }

    @objc private func updateIconRegions(_ notification: Notification? = nil) {
        guard let button = statusItem.button else { return }
        button.removeAllToolTips()
        for icon in [calendarIcon, cpuIcon] {
            button.addToolTip(icon.frame, owner: icon, userData: nil)
        }
    }

    private func monitorStatusIconDateChanges() {
        let notificationCenter = NotificationCenter.default
        let selector = #selector(systemDateDidChange(_:))

        notificationCenter.addObserver(
            self,
            selector: selector,
            name: .NSCalendarDayChanged,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: selector,
            name: .NSSystemClockDidChange,
            object: nil
        )
        notificationCenter.addObserver(
            self,
            selector: selector,
            name: .NSSystemTimeZoneDidChange,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: selector,
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    @objc private nonisolated func systemDateDidChange(_ notification: Notification) {
        Task { @MainActor [weak self] in
            self?.updateStatusIcon()
        }
    }

    private func updateStatusIcon() {
        let dateIcon = CalendarStatusIconRenderer.image(for: Date(), calendar: .autoupdatingCurrent)
        for frame in CPUDeerIcon.frames.joined() {
            statusImages[frame] = CalendarStatusIconRenderer.groupedImage(calendar: dateIcon, deer: frame)
        }
        statusItem.button?.image = statusImages[deerFrame]
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        var overDeer = false
        if let event, event.type == .leftMouseUp || event.type == .rightMouseUp {
            guard let window = sender.window else { return }
            let windowPoint = event.window === window ? event.locationInWindow : window.convertPoint(fromScreen: NSEvent.mouseLocation)
            let point = sender.convert(windowPoint, from: nil)
            guard sender.bounds.contains(point) else { return }
            overDeer = cpuIcon.frame.contains(point)
        }
        switch StatusBarInteractionRouter.action(for: event?.type, overDeer: overDeer) {
        case .toggleCalendar:
            toggleCalendar()
        case .showMenu:
            showContextMenu()
        case .toggleSystemMonitor:
            toggleSystemMonitor()
        case .showAccessibilityMenu:
            // Let AXPress return before AppKit enters menu tracking.
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200)) { [weak self] in
                self?.showAccessibilityMenu()
            }
        case .ignore:
            break
        }
    }

    private func showAccessibilityMenu() {
        guard let button = statusItem.button, button.window != nil else { return }
        let menu = NSMenu()
        menu.addItem(withTitle: "打开日历", action: #selector(toggleCalendar), keyEquivalent: "").target = self
        menu.addItem(
            withTitle: "系统监控 · \(cpuIcon.toolTip)",
            action: #selector(toggleSystemMonitor),
            keyEquivalent: ""
        ).target = self
        let displayAwakeItem = menu.addItem(
            withTitle: StatusBarMenuContent.displayAwake.title,
            action: #selector(toggleDisplayAwake),
            keyEquivalent: ""
        )
        displayAwakeItem.target = self
        displayAwakeItem.state = displayAwakeAssertionID == nil ? .off : .on
        let origin = NSPoint(x: button.bounds.minX, y: button.isFlipped ? button.bounds.maxY : button.bounds.minY)
        menu.popUp(positioning: nil, at: origin, in: button)
    }

    @objc private func toggleCalendar() {
        launcherPanelController.close()
        systemMonitorPanelController.close()
        menuController.close()
        clipboardHistoryPanelController.close()
        popoverController.toggle(relativeTo: calendarIcon)
    }

    private func showContextMenu() {
        launcherPanelController.close()
        systemMonitorPanelController.close()
        popoverController.close()
        clipboardHistoryPanelController.close()
        menuController.toggle(relativeTo: calendarIcon, isDisplayAwake: displayAwakeAssertionID != nil)
    }

    private func showManualTranslation() {
        launcherPanelController.close()
        systemMonitorPanelController.close()
        popoverController.close()
        menuController.close()
        clipboardHistoryPanelController.close()
        translationViewModel.prepareManualInput()
        translationPanelController.show()
    }

    private func translateSelectedText() {
        launcherPanelController.close()
        systemMonitorPanelController.close()
        popoverController.close()
        menuController.close()
        clipboardHistoryPanelController.close()

        do {
            let text = try selectedTextReader.selectedText(promptForPermission: true)
            translationViewModel.prepareSelectedText(text)
            translationPanelController.show()
            translationViewModel.startTranslation()
        } catch TranslationError.accessibilityPermissionRequired {
            translationViewModel.prepareManualInput(notice: .accessibilityPermissionRequired)
            translationPanelController.show()
        } catch {
            translationViewModel.prepareManualInput(notice: .noSelectedText)
            translationPanelController.show()
        }
    }

    private func showTranslationSettings() {
        launcherPanelController.close()
        systemMonitorPanelController.close()
        popoverController.close()
        menuController.close()
        clipboardHistoryPanelController.close()
        settingsWindowController.show()
    }

    private func showClipboardHistory() {
        launcherPanelController.close()
        systemMonitorPanelController.close()
        clipboardPasteExecutor.rememberFrontmostApplication()
        popoverController.close()
        menuController.close()
        translationPanelController.close()
        clipboardHistoryPanelController.toggle()
    }

    private func showLauncher() {
        systemMonitorPanelController.close()
        popoverController.close()
        menuController.close()
        clipboardHistoryPanelController.close()
        translationPanelController.close()
        launcherPanelController.toggle()
    }

    @objc private func toggleSystemMonitor() {
        launcherPanelController.close()
        popoverController.close()
        menuController.close()
        clipboardHistoryPanelController.close()
        translationPanelController.close()
        systemMonitorPanelController.toggle()
    }

    private func showCalendarFromLauncher() {
        guard calendarIcon.button?.window != nil else { return }
        toggleCalendar()
    }

    private func pasteClipboardHistoryItem(_ item: ClipboardHistoryItem) {
        guard clipboardHistoryStore.copyToPasteboard(item) else {
            presentClipboardHistoryFailure(
                message: "无法写回剪贴板",
                informativeText: "请稍后重试，或重新复制这项内容。"
            )
            return
        }

        switch clipboardPasteExecutor.pasteToRememberedApplication() {
        case .pasted:
            break
        case .accessibilityPermissionRequired:
            presentClipboardPastePermissionRequired()
        case .failed:
            presentClipboardHistoryFailure(
                message: "无法自动粘贴",
                informativeText: "内容已复制到剪贴板，你可以手动粘贴。"
            )
        }
    }

    private func presentClipboardPastePermissionRequired() {
        let alert = NSAlert()
        alert.messageText = "需要辅助功能权限"
        alert.informativeText = "内容已复制到剪贴板。授予 Invoker 辅助功能权限后，剪贴板历史可以自动粘贴到前台应用。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "打开系统设置")
        alert.addButton(withTitle: "好")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            selectedTextReader.openAccessibilitySettings()
        }
    }

    private func presentClipboardHistoryFailure(message: String, informativeText: String) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = informativeText
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")

        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func registerHotKey(
        _ controller: GlobalHotKeyController,
        configuration: GlobalHotKeyConfiguration
    ) {
        do {
            try controller.register()
        } catch {
            presentHotKeyRegistrationFailure(error, configuration: configuration)
        }
    }

    private func presentHotKeyRegistrationFailure(
        _ error: Error,
        configuration: GlobalHotKeyConfiguration
    ) {
        let alert = NSAlert()
        alert.messageText = "\(configuration.displayName)快捷键注册失败"
        alert.informativeText = "\(configuration.shortcutDescription) 可能已被系统或其他应用占用。\n\n\(error.localizedDescription)"
        alert.alertStyle = .warning
        alert.addButton(withTitle: "好")

        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
