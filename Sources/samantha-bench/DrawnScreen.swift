import AppKit
import SamanthaCore
import SamanthaTesting

extension DrawnScreen {
    struct Pen {
        func fill(_ box: Box, _ color: NSColor, radius: CGFloat = 0) {
            color.setFill()
            let rect = NSRect(x: box.x, y: height - box.y - box.height, width: box.width, height: box.height)
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        }

        func write(_ text: String, x: Int, y: Int, size: CGFloat, _ color: NSColor = .black) {
            let label = NSAttributedString(
                string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: color])
            label.draw(at: NSPoint(x: CGFloat(x), y: CGFloat(height - y) - label.size().height))
        }

        func window(_ title: String) {
            fill(Box(x: 0, y: 0, width: width, height: height), NSColor(white: 0.96, alpha: 1))
            fill(Box(x: 0, y: 0, width: width, height: 44), NSColor(white: 0.85, alpha: 1))
            write(title, x: 590, y: 12, size: 15)
        }
    }

    static func jpeg() throws -> Data {
        try jpeg { pen in
            pen.window("Sketchpad")
            pen.write("Harvest Festival", x: 400, y: 160, size: 60)
            pen.write("Saturday from noon, at the old mill", x: 450, y: 260, size: 22, .darkGray)
            pen.fill(red, NSColor(red: 0.8, green: 0.15, blue: 0.15, alpha: 1), radius: 12)
            pen.write("Discard", x: red.x + 48, y: red.y + 14, size: 20, .white)
            pen.fill(green, NSColor(red: 0.1, green: 0.55, blue: 0.25, alpha: 1), radius: 12)
            pen.write("Publish", x: green.x + 50, y: green.y + 14, size: 20, .white)
        }
    }

    static func photograph(of window: String, _ lines: [String]) throws -> Photograph {
        let jpeg = try jpeg { pen in
            pen.window(window)
            for (row, line) in lines.enumerated() { pen.write(line, x: 60, y: 80 + row * 52, size: 24) }
        }
        return Photograph(jpeg: jpeg, width: width, height: height)
    }

    private static func jpeg(_ draw: (Pen) -> Void) throws -> Data {
        guard let image = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: image)
        else { throw BenchError("Can't draw the test screen") }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context

        draw(Pen())
        context.flushGraphics()
        guard let data = image.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) else {
            throw BenchError("Can't save the test screen")
        }
        return data
    }
}
