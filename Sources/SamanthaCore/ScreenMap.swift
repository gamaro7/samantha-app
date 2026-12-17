import CoreGraphics

/// Where a picture of the screen came from. The only place that turns its pixels into positions and back.
/// Positions are in points from the top left of the main display, as macOS uses for controls and clicks, so a display
/// to the left of it has negative ones.
public struct ScreenMap: Equatable, Sendable {
    /// The longest side of a picture sent to an AI.
    public static let longEdge = 1_280

    public let display: CGDirectDisplayID
    /// The part of the screen in the picture.
    public let area: CGRect
    public let width: Int, height: Int

    /// `scale` is how many real pixels the display has for each point. A picture is never made larger than that.
    public init(display: CGDirectDisplayID, area: CGRect, scale: CGFloat) {
        let long = max(area.width, area.height, 1)
        let factor = min(scale, CGFloat(Self.longEdge) / long)
        (self.display, self.area) = (display, area)
        (width, height) = (max(1, Int((area.width * factor).rounded())), max(1, Int((area.height * factor).rounded())))
    }

    /// The middle of a pixel. Nil outside the picture.
    public func point(x: Int, y: Int) -> CGPoint? {
        guard (0..<width).contains(x), (0..<height).contains(y) else { return nil }
        return CGPoint(x: area.minX + (CGFloat(x) + 0.5) * area.width / CGFloat(width), y: area.minY + (CGFloat(y) + 0.5) * area.height / CGFloat(height))
    }

    public var pointsPerPixel: CGFloat { area.width / CGFloat(width) }

    /// Nil for a position that isn't in the picture.
    public func pixel(_ point: CGPoint) -> (x: Int, y: Int)? {
        guard area.contains(point) else { return nil }
        return (Int((point.x - area.minX) / area.width * CGFloat(width)), Int((point.y - area.minY) / area.height * CGFloat(height)))
    }
}
