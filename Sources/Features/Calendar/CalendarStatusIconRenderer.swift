import AppKit

enum CalendarStatusIconMetrics {
    static let statusItemLength: CGFloat = 24
    static let iconSpacing: CGFloat = 4
    static let groupedWidth = 2 * statusItemLength + iconSpacing
    static let imageSize = NSSize(width: 22, height: 20)
    static let badgeRect = NSRect(x: 0.75, y: 2, width: 20.5, height: 16)
    static let badgeCornerRadius: CGFloat = 3
    static let textFontSize: CGFloat = 12
    static let textWeight = NSFont.Weight.semibold
    static let textRect = NSRect(x: 0, y: 2.5, width: 22, height: 15)
}

enum CalendarStatusIconRenderer {
    static func image(for date: Date, calendar: Calendar = .current) -> NSImage {
        let size = CalendarStatusIconMetrics.imageSize
        let formatter = CalendarDisplayFormatter(calendar: calendar)
        let text = formatter.menuBarDayText(for: date) as NSString

        let image = NSImage(size: size, flipped: false) { _ in
            let badgePath = NSBezierPath(
                roundedRect: CalendarStatusIconMetrics.badgeRect,
                xRadius: CalendarStatusIconMetrics.badgeCornerRadius,
                yRadius: CalendarStatusIconMetrics.badgeCornerRadius
            )
            NSColor.black.setFill()
            badgePath.fill()

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center

            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(
                    ofSize: CalendarStatusIconMetrics.textFontSize,
                    weight: CalendarStatusIconMetrics.textWeight
                ),
                .paragraphStyle: paragraph
            ]

            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.destinationOut)
            text.draw(in: CalendarStatusIconMetrics.textRect, withAttributes: attributes)
            NSGraphicsContext.restoreGraphicsState()
            return true
        }

        image.isTemplate = true
        return image
    }

    static func groupedImage(calendar: NSImage, deer: NSImage) -> NSImage {
        let slot = CalendarStatusIconMetrics.statusItemLength
        let size = NSSize(width: CalendarStatusIconMetrics.groupedWidth, height: max(calendar.size.height, deer.size.height))
        let image = NSImage(size: size, flipped: false) { _ in
            for (index, icon) in [calendar, deer].enumerated() {
                let x = CGFloat(index) * (slot + CalendarStatusIconMetrics.iconSpacing) + (slot - icon.size.width) / 2
                icon.draw(at: NSPoint(x: x, y: (size.height - icon.size.height) / 2),
                          from: .zero, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}
