import CoreGraphics

struct CalendarPopoverPresentationLayout: Equatable {
    let origin: CGPoint
    let arrowCenterX: CGFloat
}

enum CalendarPopoverPresentationGeometry {
    static let horizontalMargin: CGFloat = 6
    static let verticalOffset: CGFloat = 4

    static func layout(
        buttonRectOnScreen: CGRect,
        screenFrame: CGRect,
        panelSize: CGSize,
        shadowPadding: CGFloat = CalendarPopoverMetrics.shadowPadding,
        arrowHorizontalMargin: CGFloat = CalendarPopoverMetrics.arrowHorizontalMargin
    ) -> CalendarPopoverPresentationLayout {
        let bodyWidth = panelSize.width - 2 * shadowPadding
        let preferredBodyX = buttonRectOnScreen.midX - bodyWidth / 2
        let minX = screenFrame.minX + horizontalMargin
        let maxX = max(minX, screenFrame.maxX - bodyWidth - horizontalMargin)
        let bodyX = min(max(preferredBodyX, minX), maxX)
        let x = bodyX - shadowPadding
        let y = buttonRectOnScreen.minY - verticalOffset - panelSize.height + shadowPadding
        let preferredArrowCenterX = buttonRectOnScreen.midX - bodyX
        let arrowCenterX = min(max(preferredArrowCenterX, arrowHorizontalMargin), bodyWidth - arrowHorizontalMargin)

        return CalendarPopoverPresentationLayout(
            origin: CGPoint(x: x, y: y),
            arrowCenterX: arrowCenterX
        )
    }
}
