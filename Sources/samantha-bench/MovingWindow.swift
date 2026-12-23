import AVFoundation
import AppKit
import SamanthaControl
import SamanthaCore
import ScreenCaptureKit

@MainActor
struct MovingWindow {
    nonisolated static let wrap = 1 << 16
    private static let frames = 60 * 150, size = CGSize(width: 960, height: 540)

    let name: String
    let app: NSRunningApplication
    private let profile: BrowserProfile?
    var knowsTime: Bool { name != "QuickTime Player" }

    init(_ name: String, in folder: URL) async throws {
        guard Self.running(name).isEmpty || name == "Google Chrome" else { throw BenchError("Quit \(name) first, so that this doesn't touch your windows") }
        let old = Self.running(name)
        if name == "QuickTime Player" {
            let film = folder.appending(path: "Samantha test film.mp4")
            try await Self.makeFilm(at: film)
            (profile, self.name) = (nil, name)
            try AppProbe.shell("/usr/bin/open", "-a", name, film.path)
        } else {
            let page = folder.appending(path: "clock.html"), profile = try BrowserProfile(for: name)
            try Data(Self.page.utf8).write(to: page)
            (self.profile, self.name) = (profile, name)
            try profile.open(page.path)
        }
        app = try await waitFor("\(name)'s window", seconds: 15) { @MainActor in Self.running(name).first { !old.contains($0) } }
        try await Task.sleep(for: .seconds(3))
        guard name == "QuickTime Player" else { return }
        try EndToEnd.needAccessibility()
        app.activate()
        try await Task.sleep(for: .milliseconds(500))
        Keys.press(KeyCombo([], "space"), to: app.processIdentifier)
    }

    func window() async throws -> SCWindow {
        for _ in 0..<40 {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let windows = content.windows.filter { $0.owningApplication?.processID == app.processIdentifier && $0.windowLayer == 0 && $0.frame.width > 300 }
            if let largest = windows.max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) { return largest }
            try await Task.sleep(for: .milliseconds(250))
        }
        throw BenchError("the window of \(name) didn't open")
    }

    private func element() async throws -> (AXElement, CGRect) {
        let frame = try await window().frame
        guard let element = AXElement.app(app.processIdentifier).elements(kAXWindowsAttribute).first(where: { $0.frame == frame }) else { throw BenchError("\(name)'s window can't be found") }
        return (element, frame)
    }

    func move(to point: CGPoint) async throws {
        var point = point
        guard let place = AXValueCreate(.cgPoint, &point) else { return }
        try await element().0.set(kAXPositionAttribute, place)
        try await Task.sleep(for: .seconds(1))
    }

    func fillScreen() async throws {
        let (element, frame) = try await element()
        app.activate()
        try await Task.sleep(for: .milliseconds(500))
        if knowsTime { EndToEnd.clickByHand(at: CGPoint(x: frame.midX, y: frame.midY)) } else { element.fillScreen(true) }
        try await Task.sleep(for: .seconds(3))
    }

    func isFilmFull(_ window: ShownWindow) -> Bool { !knowsTime || window.title?.contains(Self.fullTitle) == true }

    func moved(from old: Int, to new: Int) -> String { String(format: "%.1f", Double((new - old + Self.wrap) % Self.wrap) / (knowsTime ? 1_000 : 60)) }

    func close() async {
        app.terminate()
        for _ in 0..<50 where !app.isTerminated { try? await Task.sleep(for: .milliseconds(100)) }
        profile?.remove()
    }

    nonisolated static func stamp(_ brightness: (Int) -> UInt8) -> Int { (0..<16).reduce(0) { $0 | (brightness($1) > 127 ? 1 << $1 : 0) } }

    private static func running(_ name: String) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.localizedName == name && $0.activationPolicy == .regular }
    }

    private static func makeFilm(at file: URL) async throws {
        let writer = try AVAssetWriter(outputURL: file, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
        ])
        let pictures = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
        ])
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            var made: CVPixelBuffer?
            guard let pool = pictures.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let made else { throw BenchError("The test film couldn't be made") }
            CVPixelBufferLockBaseAddress(made, [])
            if let context = CGContext(data: CVPixelBufferGetBaseAddress(made), width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(made),
                                       space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) {
                context.setFillColor(NSColor(hue: Double(frame % 600) / 600, saturation: 0.6, brightness: 0.6, alpha: 1).cgColor)
                context.fill(CGRect(origin: .zero, size: size))
                for bit in 0..<16 {
                    context.setFillColor(frame >> bit & 1 == 1 ? .white : .black)
                    context.fill(CGRect(x: size.width * CGFloat(bit) / 16, y: size.height * 0.25, width: size.width / 16, height: size.height * 0.45))
                }
            }
            CVPixelBufferUnlockBaseAddress(made, [])
            pictures.append(made, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 60))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw BenchError("The test film couldn't be made: \(writer.error?.localizedDescription ?? "no reason given")") }
    }

    private static let fullTitle = "Samantha film"

    private static let page = """
        <!doctype html><title>Samantha test film</title>
        <style>html,body{margin:0;height:100%;overflow:hidden}canvas{width:100vw;height:100vh;display:block}</style><canvas></canvas>
        <script>
        const canvas = document.querySelector("canvas"), pen = canvas.getContext("2d", {alpha: false})
        const draw = () => {
          const wide = canvas.width = innerWidth, high = canvas.height = innerHeight, now = Date.now() % \(wrap)
          pen.fillStyle = `hsl(${now / 40 % 360} 60% 45%)`
          pen.fillRect(0, 0, wide, high)
          for (let bit = 0; bit < 16; bit++) { pen.fillStyle = now >> bit & 1 ? "#fff" : "#000"; pen.fillRect(wide * bit / 16, high * .25, wide / 16 + 1, high * .5) }
          requestAnimationFrame(draw)
        }
        draw()
        onclick = () => canvas.requestFullscreen()
        document.onfullscreenchange = () => document.title = document.fullscreenElement ? "\(fullTitle)" : "Samantha test film"
        </script>
        """
}
