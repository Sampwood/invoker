import AppKit
import XCTest
@testable import Invoker

final class CPUStatusIndicatorTests: XCTestCase {
    @MainActor
    func testReducedMotionStopsFramesButTracksLoadAndResumesPlayback() {
        var shown: [NSImage] = []
        let animator = CPUDeerAnimator { shown.append($0) }
        defer { animator.update(usage: nil) }
        animator.setReducedMotion(true)
        animator.update(usage: 0.4)
        XCTAssertTrue(shown.last === CPUDeerIcon.frames[CPUDeerGait.trot.rawValue][0])
        animator.update(usage: 0.8)
        animator.update(usage: 0.8)
        XCTAssertTrue(shown.last === CPUDeerIcon.frames[CPUDeerGait.sprint.rawValue][0])
        let staticCount = shown.count
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        XCTAssertEqual(shown.count, staticCount)

        animator.setReducedMotion(false)
        let initialCount = shown.count
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
        XCTAssertGreaterThan(shown.count, initialCount)
        for image in shown {
            XCTAssertTrue(image.isTemplate)
            XCTAssertEqual(image.size, NSSize(width: 22, height: 20))
        }
    }

    func testGaitsFollowLoadAndRequireTwoConsecutiveHighSamples() {
        var pace = CPUDeerPace()
        XCTAssertEqual([0.12, 0.25, 0.70, 0.82, 0.69, 0.24].map { pace.gait(for: $0) },
                       [.walk, .trot, .trot, .sprint, .trot, .walk])
        XCTAssertEqual([0.72, 0.42, 0.81, 0.70].map { pace.gait(for: $0) },
                       [.trot, .trot, .trot, .sprint])
        XCTAssertEqual(pace.gait(for: nil), .waiting)
        XCTAssertEqual(pace.gait(for: 0.90), .trot)
    }

    @MainActor
    func testSamplerDistinguishesWaitingFromIdleAndResetsAfterSleep() {
        var ticks = host_cpu_load_info(cpu_ticks: (20, 10, 50, 0))
        let sampler = CPUUsageSampler { ticks }
        sampler.start()
        defer { sampler.stop() }
        XCTAssertNil(sampler.latestUsage)

        ticks.cpu_ticks.2 += 100
        sampler.sample()
        XCTAssertEqual(sampler.latestUsage, 0)
        sampler.stop()
        ticks.cpu_ticks.0 += 500
        sampler.start()
        XCTAssertNil(sampler.latestUsage)

        ticks.cpu_ticks.0 += 70
        ticks.cpu_ticks.2 += 30
        sampler.sample()
        XCTAssertEqual(sampler.latestUsage, 0.7)
    }

    @MainActor
    func testPanelRefreshUsesLatestSampleWithoutReadingCPUAgain() {
        var reads = 0
        let sampler = CPUUsageSampler {
            reads += 1
            let count = UInt32(reads)
            return host_cpu_load_info(cpu_ticks: (count, 0, 3 * count, 0))
        }
        let model = SystemMonitorViewModel(cpuSampler: sampler)
        sampler.sample()
        sampler.sample()
        model.refresh()
        XCTAssertEqual(model.snapshot.cpuUsage, 0.25)
        model.refresh()
        XCTAssertEqual(reads, 2)
    }
}
