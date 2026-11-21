import AppKit

enum CPUDeerGait: Int, CaseIterable {
    case waiting, walk, trot, sprint

    var framesPerSecond: Double {
        switch self {
        case .waiting: 0
        case .walk: 2
        case .trot: 4
        case .sprint: 8
        }
    }
}

struct CPUDeerPace {
    private var previousWasHigh = false

    mutating func gait(for usage: Double?) -> CPUDeerGait {
        let high = (usage ?? 0) >= 0.70
        defer { previousWasHigh = high }
        guard let usage else { return .waiting }
        if high && previousWasHigh { return .sprint }
        return usage >= 0.25 ? .trot : .walk
    }
}

@MainActor
enum CPUDeerIcon {
    static let frames = CPUDeerGait.allCases.map { gait in
        (0..<(gait == .waiting ? 1 : 4)).map { frame in
            let image = NSImage(size: NSSize(width: 22, height: 20), flipped: true) { _ in
                draw(gait: gait, frame: frame)
                return true
            }
            image.isTemplate = true
            return image
        }
    }

    private static func draw(gait: CPUDeerGait, frame: Int) {
        let stride: CGFloat
        let lean: CGFloat
        switch gait {
        case .waiting: (stride, lean) = (0, 0)
        case .walk: (stride, lean) = (1.4, 0)
        case .trot: (stride, lean) = (3.0, 0.6)
        case .sprint: (stride, lean) = (4.9, 1.2)
        }

        let swing: [CGFloat] = [1, 0, -1, 0]
        let lift: [CGFloat] = [0, 1, 0, 0]
        let bob = (frame == 0 || frame == 3) ? stride * 0.24 : 0
        NSColor.black.set()

        func leg(at hip: CGFloat, reach: CGFloat, phase: Int) {
            let hoof = hip + reach * swing[phase]
            let floor = 18.5 - abs(reach) * lift[phase] * 0.7 - bob
            let leg = NSBezierPath()
            leg.move(to: NSPoint(x: hip, y: 11.4 - bob))
            let knee = (hip + hoof) / 2 + (hip < 10 ? -1.0 : 0.5)
            leg.line(to: NSPoint(x: knee, y: floor - 2.8))
            leg.line(to: NSPoint(x: hoof, y: floor))
            leg.line(to: NSPoint(x: hoof + 0.45, y: floor))
            leg.lineWidth = 1.15
            leg.lineCapStyle = .round
            leg.lineJoinStyle = .round
            leg.stroke()
        }
        let farLegPhase = (frame + (gait == .sprint ? 1 : 2)) % 4
        leg(at: 7.4, reach: -stride, phase: farLegPhase)
        leg(at: 12.1, reach: stride, phase: farLegPhase)
        leg(at: 5.9, reach: -stride, phase: frame)
        leg(at: 13.2, reach: stride, phase: frame)

        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x, y: y - bob) }
        let body = NSBezierPath()
        body.move(to: point(4.1, 9.7))
        body.line(to: point(1.6, 8.0))
        body.curve(to: point(4.5, 11.2), controlPoint: point(1.9, 10.8))
        body.curve(to: point(9.1, 12.3), controlPoint1: point(4.3, 13.7), controlPoint2: point(7.1, 13.6))
        body.curve(to: point(14.0, 11.8), controlPoint: point(11.5, 11.3))
        body.line(to: point(17.2, 7.1 + lean))
        body.line(to: point(20.5, 7.4 + lean))
        body.line(to: point(21.1, 6.4 + lean))
        body.line(to: point(17.6, 4.8 + lean))
        body.line(to: point(15.8, 5.0 + lean))
        body.line(to: point(13.3, 4.2 + lean))
        body.line(to: point(14.8, 6.5 + lean))
        body.curve(to: point(11.4, 8.7), controlPoint: point(13.4, 8.6 + lean))
        body.curve(to: point(4.1, 9.7), controlPoint1: point(8.9, 8.8), controlPoint2: point(6, 7.8))
        body.close()
        body.fill()

        let antlers = NSBezierPath()
        antlers.move(to: point(16.8, 5.5 + lean))
        antlers.line(to: point(15.9, 3.5 + lean))
        antlers.line(to: point(12.9, 2.9 + lean))
        antlers.line(to: point(11.8, 1.3 + lean))
        antlers.move(to: point(14.6, 3.2 + lean))
        antlers.line(to: point(14.1, 1.2 + lean))
        antlers.move(to: point(16.2, 4.1 + lean))
        antlers.line(to: point(17.4, 2.5 + lean))
        antlers.line(to: point(17.4, 1.2 + lean))
        antlers.lineCapStyle = .round
        antlers.lineJoinStyle = .round
        antlers.lineWidth = 1.05
        antlers.stroke()
    }
}
