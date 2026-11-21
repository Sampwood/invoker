import AppKit

@MainActor
final class CPUDeerAnimator: NSObject {
    private let display: (NSImage) -> Void
    private var pace = CPUDeerPace()
    private var gait = CPUDeerGait.waiting
    private var frame = 0
    private var timer: Timer?
    private var reducedMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    init(display: @escaping (NSImage) -> Void) {
        self.display = display
        super.init()
        display(CPUDeerIcon.frames[gait.rawValue][0])
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(displayOptionsChanged(_:)),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
    }

    func update(usage: Double?) {
        let next = pace.gait(for: usage)
        guard next != gait else { return }
        gait = next
        restartPlayback()
    }

    @objc private func displayOptionsChanged(_ notification: Notification) {
        setReducedMotion(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }

    func setReducedMotion(_ enabled: Bool) {
        guard enabled != reducedMotion else { return }
        reducedMotion = enabled
        restartPlayback()
    }

    private func restartPlayback() {
        timer?.invalidate()
        timer = nil
        frame = 0
        display(CPUDeerIcon.frames[gait.rawValue][frame])
        guard !reducedMotion, gait != .waiting else { return }
        let interval = 1 / gait.framesPerSecond
        let timer = Timer(fireAt: Date(timeIntervalSinceNow: interval), interval: interval, target: self,
                          selector: #selector(advance(_:)), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func advance(_ sender: Timer) {
        let frames = CPUDeerIcon.frames[gait.rawValue]
        frame = (frame + 1) % frames.count
        display(frames[frame])
    }
}
