import AppKit
import ScreenCaptureKit

struct Picture {
    let base: UnsafeMutableRawPointer, row: Int, wide: Int, high: Int, time: Double

    func sum(_ rows: Range<Int>, _ columns: Range<Int>, from start: UInt64) -> UInt64 {
        var sum = start
        for y in rows {
            let line = base.advanced(by: y * row).assumingMemoryBound(to: UInt32.self)
            for x in columns { sum = (sum ^ UInt64(line[x])) &* 1_099_511_628_211 }
        }
        return sum
    }
}

@MainActor
final class MovingMark {
    nonisolated static let side: CGFloat = 24
    private let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: side, height: side), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    init() {
        (panel.level, panel.ignoresMouseEvents, panel.isReleasedWhenClosed) = (NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.maximumWindow))), true, false)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let view = NSView(frame: CGRect(x: 0, y: 0, width: Self.side, height: Self.side)), change = CABasicAnimation(keyPath: "backgroundColor")
        view.wantsLayer = true
        (change.fromValue, change.toValue, change.duration, change.autoreverses, change.repeatCount) = (CGColor(gray: 0, alpha: 1), CGColor(gray: 1, alpha: 1), 1, true, .infinity)
        panel.contentView = view
        panel.orderFrontRegardless()
        view.layer?.add(change, forKey: "change")
    }

    func close() { panel.close() }
}

final class Filming: NSObject, SCStreamOutput, @unchecked Sendable {
    private let read: (Picture) -> Void
    private var stream: SCStream?

    @MainActor init(_ frame: CGRect? = nil, on number: CGDirectDisplayID = CGMainDisplayID(), shrunk: Int, _ read: @escaping (Picture) -> Void) async throws {
        self.read = read
        super.init()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == number }) else { throw BenchError("There's no display \(number)") }
        let how = SCStreamConfiguration(), frame = frame ?? CGRect(x: 0, y: 0, width: display.width, height: display.height)
        how.sourceRect = CGRect(x: frame.minX, y: CGFloat(display.height) - frame.maxY, width: frame.width, height: frame.height)
        (how.width, how.height, how.showsCursor, how.pixelFormat, how.queueDepth) = (Int(frame.width) / shrunk, Int(frame.height) / shrunk, false, kCVPixelFormatType_32BGRA, 8)
        (how.colorSpaceName, how.minimumFrameInterval) = (CGColorSpace.sRGB, CMTime(value: 1, timescale: 120))
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: how, delegate: nil)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "filming", qos: .userInteractive))
        try await stream.startCapture()
        self.stream = stream
    }

    @MainActor func stop() async throws { try await stream?.stopCapture() }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let picture = buffer.imageBuffer else { return }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(picture) else { return }
        read(Picture(base: base, row: CVPixelBufferGetBytesPerRow(picture), wide: CVPixelBufferGetWidth(picture), high: CVPixelBufferGetHeight(picture), time: buffer.presentationTimeStamp.seconds))
    }
}

final class Camera: @unchecked Sendable {
    private let lock = NSLock()
    private let corner: Int
    private var seen: [Double] = [], marked: [Double] = [], last: UInt64 = 0, lastMark: UInt64 = 0, color: [Int] = [], filming: Filming?

    @MainActor init(_ frame: CGRect? = nil, on number: CGDirectDisplayID = CGMainDisplayID(), shrunk: Int = 1, mark: MovingMark? = nil) async throws {
        corner = mark == nil ? 0 : Int(MovingMark.side) / shrunk
        filming = try await Filming(frame, on: number, shrunk: shrunk) { [weak self] in self?.read($0) }
    }

    var times: [Double] { lock.withLock { seen } }
    var middle: [Int] { lock.withLock { color } }
    var gaps: [Double] { zip(times.dropFirst(), times).map { ($0 - $1) * 1_000 } }
    var marks: [Double] { lock.withLock { marked } }
    func clear() { lock.withLock { (seen, marked) = ([], []) } }
    @MainActor func stop() async throws { try await filming?.stop() }

    private func read(_ picture: Picture) {
        let above = picture.high - corner, start: UInt64 = 14_695_981_039_346_656_037
        let sum = picture.sum(above..<picture.high, corner..<picture.wide, from: picture.sum(0..<above, 0..<picture.wide, from: start))
        let mark = picture.sum(above..<picture.high, 0..<corner, from: start)
        let middle = (0..<3).map { Int(picture.base.load(fromByteOffset: picture.high / 2 * picture.row + picture.wide / 2 * 4 + 2 - $0, as: UInt8.self)) }
        lock.withLock {
            if sum != last { (last, seen, color) = (sum, seen + [picture.time], middle) }
            if mark != lastMark { (lastMark, marked) = (mark, marked + [picture.time]) }
        }
    }
}
