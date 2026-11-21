import AppKit

@MainActor
final class CPUUsageSampler: NSObject {
    private(set) var latestUsage: Double?
    var onSample: ((Double?) -> Void)?

    private let readTicks: () -> host_cpu_load_info?
    private var previous: host_cpu_load_info?
    private var timer: Timer?

    init(readTicks: @escaping () -> host_cpu_load_info? = CPUUsageSampler.systemTicks) {
        self.readTicks = readTicks
        super.init()
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.addObserver(self, selector: #selector(willSleep(_:)), name: NSWorkspace.willSleepNotification, object: nil)
        notifications.addObserver(self, selector: #selector(didWake(_:)), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func willSleep(_ notification: Notification) { stop() }
    @objc private func didWake(_ notification: Notification) { start() }

    func start() {
        guard timer == nil else { return }
        sample()
        let timer = Timer(fire: Date(timeIntervalSinceNow: 2), interval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer.tolerance = 0.2
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        previous = nil
        latestUsage = nil
        onSample?(nil)
    }

    func sample() {
        let ticks = readTicks()
        defer { previous = ticks }
        guard let current = ticks?.cpu_ticks, let last = previous?.cpu_ticks else {
            onSample?(nil)
            return
        }

        // Mach reports wrapping UInt32 counters in user, system, idle, nice order.
        let busy = UInt64(current.0 &- last.0) + UInt64(current.1 &- last.1) + UInt64(current.3 &- last.3)
        let total = busy + UInt64(current.2 &- last.2)
        guard total > 0 else {
            onSample?(nil)
            return
        }
        let usage = Double(busy) / Double(total)
        latestUsage = usage
        onSample?(usage)
    }

    private nonisolated static func systemTicks() -> host_cpu_load_info? {
        var ticks = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: ticks) / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &ticks) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        return result == KERN_SUCCESS ? ticks : nil
    }
}
