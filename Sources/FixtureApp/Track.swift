import AppKit

struct Track {
    let bar: NSRect
    var value: Double
    let fill: NSColor

    var knob: NSRect { NSRect(x: bar.minX + bar.width * value - 12, y: bar.midY - 12, width: 24, height: 24) }
    var percent: Int { Int((value * 100).rounded()) }

    mutating func move(to x: Double) { value = ((x - bar.minX) / bar.width).clamped(to: 0...1) }

    func draw() {
        let round = bar.height / 2
        NSColor(white: 0.35, alpha: 1).setFill()
        NSBezierPath(roundedRect: bar, xRadius: round, yRadius: round).fill()
        fill.setFill()
        NSBezierPath(roundedRect: NSRect(x: bar.minX, y: bar.minY, width: bar.width * value, height: bar.height), xRadius: round, yRadius: round).fill()
        NSBezierPath(ovalIn: NSRect(x: bar.minX + bar.width * value - 6, y: bar.midY - 6, width: 12, height: 12)).fill()
    }
}

enum Clock {
    static func seconds(_ text: String) -> Int { text.split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) } }
    static func text(_ seconds: Int) -> String { String(format: "%d:%02d", seconds / 60, seconds % 60) }
    static func elapsed(_ track: Track, of length: String) -> Int { Int((track.value * Double(seconds(length))).rounded()) }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
