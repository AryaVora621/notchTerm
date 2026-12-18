import CoreGraphics

public struct NotchOverlayLayout {
    public enum Presentation {
        case collapsed
        case expanded
    }

    public var collapsedSize: CGSize
    public var expandedSize: CGSize
    public var notchExclusionSize: CGSize
    public var activationSize: CGSize
    public var topInset: CGFloat

    public init(
        collapsedSize: CGSize = CGSize(width: 360, height: 32),
        expandedSize: CGSize = CGSize(width: 720, height: 320),
        notchExclusionSize: CGSize = CGSize(width: 200, height: 32),
        activationSize: CGSize = CGSize(width: 360, height: 32),
        topInset: CGFloat = 0
    ) {
        self.collapsedSize = collapsedSize
        self.expandedSize = expandedSize
        self.notchExclusionSize = notchExclusionSize
        self.activationSize = activationSize
        self.topInset = topInset
    }

    public func frame(
        for presentation: Presentation,
        screenFrame: CGRect,
        visibleFrame: CGRect
    ) -> CGRect {
        let size = presentation == .collapsed ? collapsedSize : expandedSize
        let x = screenFrame.midX - size.width / 2
        let y = screenFrame.maxY - topInset - size.height

        return CGRect(
            x: x.rounded(.toNearestOrAwayFromZero),
            y: y.rounded(.toNearestOrAwayFromZero),
            width: size.width,
            height: size.height
        )
    }

    public func notchExclusionFrame(in overlayFrame: CGRect) -> CGRect {
        CGRect(
            x: overlayFrame.midX - notchExclusionSize.width / 2,
            y: overlayFrame.maxY - notchExclusionSize.height,
            width: notchExclusionSize.width,
            height: notchExclusionSize.height
        )
    }

    public func collapsedContentBandFrame(in overlayFrame: CGRect) -> CGRect {
        CGRect(
            x: overlayFrame.minX,
            y: overlayFrame.minY,
            width: overlayFrame.width,
            height: overlayFrame.height
        )
    }

    public func activationFrame(screenFrame: CGRect) -> CGRect {
        CGRect(
            x: screenFrame.midX - activationSize.width / 2,
            y: screenFrame.maxY - topInset - activationSize.height,
            width: activationSize.width,
            height: activationSize.height
        )
    }

    public func isActivationPoint(_ point: CGPoint, screenFrame: CGRect) -> Bool {
        activationFrame(screenFrame: screenFrame).contains(point)
    }

    /// The region the cursor must stay within to keep the overlay expanded.
    /// This is the full expanded overlay frame, padded so small cursor drift
    /// near the panel edge does not trigger an immediate collapse.
    public func expandedKeepOpenFrame(screenFrame: CGRect, padding: CGFloat = 12) -> CGRect {
        frame(for: .expanded, screenFrame: screenFrame, visibleFrame: screenFrame)
            .insetBy(dx: -padding, dy: -padding)
    }

    public func isWithinExpanded(_ point: CGPoint, screenFrame: CGRect, padding: CGFloat = 12) -> Bool {
        expandedKeepOpenFrame(screenFrame: screenFrame, padding: padding).contains(point)
    }
}
