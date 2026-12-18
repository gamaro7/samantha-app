import CoreGraphics

public struct ScreenMap: Equatable, Sendable {
    public static let longEdge = 1_600

    public let display: CGDirectDisplayID
    public let area: CGRect
    public let width: Int, height: Int

    public init(display: CGDirectDisplayID, area: CGRect, scale: CGFloat, longEdge: Int = Self.longEdge) {
        let long = max(area.width, area.height, 1)
        let factor = min(scale, CGFloat(longEdge) / long)
        (self.display, self.area) = (display, area)
        (width, height) = (max(1, Int((area.width * factor).rounded())), max(1, Int((area.height * factor).rounded())))
    }

    public func point(x: Int, y: Int) -> CGPoint? {
        guard (0..<width).contains(x), (0..<height).contains(y) else { return nil }
        return CGPoint(x: area.minX + (CGFloat(x) + 0.5) * area.width / CGFloat(width), y: area.minY + (CGFloat(y) + 0.5) * area.height / CGFloat(height))
    }

    public var pointsPerPixel: CGFloat { area.width / CGFloat(width) }

    public func pixel(_ point: CGPoint) -> (x: Int, y: Int)? {
        guard area.contains(point) else { return nil }
        return (Int((point.x - area.minX) / area.width * CGFloat(width)), Int((point.y - area.minY) / area.height * CGFloat(height)))
    }
}
