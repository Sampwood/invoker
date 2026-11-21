import Darwin
import Foundation

struct SystemMonitorSnapshot {
    let cpuUsage: Double?
    let memoryUsage: Double
    let usedMemory: UInt64
    let totalMemory: UInt64
    let usedDisk: UInt64
    let totalDisk: UInt64
    let uptime: TimeInterval
}

@MainActor
final class SystemMonitorViewModel: ObservableObject {
    @Published private(set) var snapshot: SystemMonitorSnapshot

    private let cpuSampler: CPUUsageSampler

    init(cpuSampler: CPUUsageSampler) {
        self.cpuSampler = cpuSampler
        snapshot = SystemMonitorSnapshot(
            cpuUsage: nil,
            memoryUsage: 0,
            usedMemory: 0,
            totalMemory: ProcessInfo.processInfo.physicalMemory,
            usedDisk: 0,
            totalDisk: 0,
            uptime: ProcessInfo.processInfo.systemUptime
        )
    }

    func refresh() {
        let memory = readMemory()
        let disk = readDisk()

        snapshot = SystemMonitorSnapshot(
            cpuUsage: cpuSampler.latestUsage,
            memoryUsage: memory.usedRatio,
            usedMemory: memory.used,
            totalMemory: memory.total,
            usedDisk: disk.used,
            totalDisk: disk.total,
            uptime: ProcessInfo.processInfo.systemUptime
        )
    }

    private func readMemory() -> (used: UInt64, total: UInt64, usedRatio: Double) {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride
        )
        var pageSize: vm_size_t = 0
        let pageSizeResult = host_page_size(mach_host_self(), &pageSize)

        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, pageSizeResult == KERN_SUCCESS else {
            let total = ProcessInfo.processInfo.physicalMemory
            return (0, total, 0)
        }

        let usedPages = UInt64(statistics.active_count)
            + UInt64(statistics.inactive_count)
            + UInt64(statistics.wire_count)
            + UInt64(statistics.compressor_page_count)
        let used = usedPages * UInt64(pageSize)
        let total = ProcessInfo.processInfo.physicalMemory
        return (used, total, total > 0 ? Double(used) / Double(total) : 0)
    }

    private func readDisk() -> (used: UInt64, total: UInt64) {
        let path = FileManager.default.homeDirectoryForCurrentUser.path
        guard
            let values = try? FileManager.default.attributesOfFileSystem(forPath: path),
            let total = values[.systemSize] as? NSNumber,
            let free = values[.systemFreeSize] as? NSNumber
        else {
            return (0, 0)
        }

        let totalBytes = total.uint64Value
        let freeBytes = free.uint64Value
        return (totalBytes > freeBytes ? totalBytes - freeBytes : 0, totalBytes)
    }
}
