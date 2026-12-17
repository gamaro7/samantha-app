import AppKit

/// A picture of a window that doesn't exist, so no real screen is ever sent to an AI during a test.
enum DrawnScreen {
    struct Box {
        let x: Int, y: Int, width: Int, height: Int
        func contains(x: Int, y: Int) -> Bool {
            (self.x...self.x + width).contains(x) && (self.y...self.y + height).contains(y)
        }
    }

    static let width = 1_280, height = 800
    static let green = Box(x: 890, y: 560, width: 180, height: 56)
    static let red = Box(x: 210, y: 560, width: 180, height: 56)

    static func jpeg() throws -> Data {
        guard let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: image)
        else { throw BenchError("Can't draw the test screen") }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context

        func fill(_ box: Box, _ color: NSColor, radius: CGFloat = 0) {
            color.setFill()
            // Positions count from the top, and AppKit draws from the bottom.
            let rect = NSRect(x: box.x, y: height - box.y - box.height, width: box.width, height: box.height)
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        }
        func write(_ text: String, x: Int, y: Int, size: CGFloat, _ color: NSColor = .black) {
            let label = NSAttributedString(
                string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color])
            label.draw(at: NSPoint(x: CGFloat(x), y: CGFloat(height - y) - label.size().height))
        }
        fill(Box(x: 0, y: 0, width: width, height: height), NSColor(white: 0.96, alpha: 1))
        fill(Box(x: 0, y: 0, width: width, height: 44), NSColor(white: 0.85, alpha: 1))
        write("Sketchpad", x: 590, y: 12, size: 15)
        write("Harvest Festival", x: 400, y: 160, size: 60)
        write("Saturday from noon, at the old mill", x: 450, y: 260, size: 22, .darkGray)
        fill(red, NSColor(red: 0.8, green: 0.15, blue: 0.15, alpha: 1), radius: 12)
        write("Discard", x: red.x + 48, y: red.y + 14, size: 20, .white)
        fill(green, NSColor(red: 0.1, green: 0.55, blue: 0.25, alpha: 1), radius: 12)
        write("Publish", x: green.x + 50, y: green.y + 14, size: 20, .white)
        context.flushGraphics()
        guard let data = image.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else {
            throw BenchError("Can't save the test screen")
        }
        return data
    }
}
