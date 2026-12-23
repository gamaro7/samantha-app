import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import ScreenCaptureKit
import SwiftUI

@MainActor
enum FaceBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        try EndToEnd.needScreenRecording()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        let runs = options.int("runs", 3), full = options.string("film", "")
        guard let accent = try Stage.store().profiles.first(where: { $0.id == "samantha" })?.accentColor else { throw BenchError("The Samantha profile is missing") }
        let folder = URL.temporaryDirectory.appending(path: "samantha-face-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let limit = Task {
            try await Task.sleep(for: .seconds(runs * 25 + 60))
            print("FAILED: it took too long")
            exit(1)
        }
        defer { limit.cancel() }
        if !full.isEmpty { return try await film(in: full, options, accent, folder) }
        let film = try await MovingWindow("QuickTime Player", in: folder), page: MovingWindow
        do { page = try await MovingWindow("Google Chrome", in: folder) } catch { await film.close(); throw error }
        var failed = 0
        do {
            let face = Face(accent: accent), windows = try await (Guest(page), Guest(film))
            let screen = try await ScreenFilm(around: face.place, ground: Cover.ground(accent))
            for round in 1...runs {
                screen.clear()
                try await face.rise(behind: windows.0, saying: "Reading a page") { screen.mark($0) }
                try await Task.sleep(for: .seconds(3))
                let there = try await face.change(to: windows.1, saying: "Looking at the film") { screen.mark($0) }
                try await Task.sleep(for: .seconds(3))
                let back = try await face.change(to: windows.0, saying: "Back to the page") { screen.mark($0) }
                try await Task.sleep(for: .seconds(2))
                try await face.leave { screen.mark($0) }
                let isHome = [windows.0, windows.1].allSatisfy { $0.element.frame == $0.home }
                let seen = screen.report, passed = seen.flickers == 0 && seen.uncovered == 0 && face.strangers == 0 && seen.frames > 100 && face.sizes.count == 1 && face.misplaced == 0 && isHome
                if !passed { failed += 1 }
                report("the real window over her red, round \(round)", passed, [
                    "\(seen.frames) frames while she was up, \(seen.flickers) with anything but red around the windows", "\(seen.changing) frames while a window was resized, coming, changing and going, \(seen.uncovered) not all red",
                    "\(face.strangers) windows of other apps over the red", "all red for \(there) and \(back) ms between windows", "shown at \(face.sizes.sorted().joined(separator: " and ")), \(face.misplaced) off the middle", isHome ? "both back at their own size and place" : "NOT BACK: \([windows.0, windows.1].map { "\($0.home) is \($0.element.frame ?? .zero)" })", "her red reads \(seen.color)",
                ].joined(separator: "; "))
                try await Task.sleep(for: .seconds(1))
            }
            try await screen.stop()
        } catch { print("FAIL  \(error)"); failed += 1 }
        await film.close()
        await page.close()
        report("face to face", failed == 0, "\(failed) of \(runs) rounds failed")
    }

    private static func film(in name: String, _ options: Options, _ accent: String, _ folder: URL) async throws {
        let source = try await MovingWindow(name, in: folder), runs = options.int("runs", 3)
        var failed = 0
        do {
            let face = Face(accent: accent), screen = try await ScreenFilm(around: face.place, ground: Cover.ground(accent)), clock = ContinuousClock()
            try await source.fillScreen()
            let guest = try await Guest(source), whole = guest.home, isWhole = { guest.element.bool("AXFullScreen") == true && guest.element.frame == whole && source.isFilmFull(guest.element) }
            guard isWhole() else { throw BenchError("the film isn't in full screen") }
            for round in 1...runs {
                screen.look(at: whole)
                try await Task.sleep(for: .seconds(1))
                let before = screen.watched
                var since = clock.now
                await face.join(over: whole, saying: "Watching with you")
                let rose = Int((clock.now - since).milliseconds)
                screen.look(at: whole)
                try await Task.sleep(for: .seconds(3))
                let during = screen.watched, isKept = isWhole()
                since = clock.now
                try await face.leave()
                let left = Int((clock.now - since).milliseconds)
                screen.look(at: whole)
                try await Task.sleep(for: .seconds(1.5))
                let after = screen.watched
                let passed = isKept && isWhole() && during.lined == during.frames && before.lined + after.lined == 0 && during.pictures > 150 && after.pictures > 75
                if !passed { failed += 1 }
                report("her line over \(name) in full screen, round \(round)", passed, [
                    "up after \(rose) ms", "the user's screen back after \(left) ms", isKept && isWhole() ? "in full screen all along" : "NOT in full screen all along",
                    "new pictures \(before.pictures) in the second before, \(during.pictures) in 3 s with her, \(after.pictures) in 1.5 s after",
                    "the film moved on \(source.moved(from: before.stamp, to: after.stamp)) s in \(String(format: "%.1f", after.time - before.time)) s",
                    "her strip there in \(during.lined) of \(during.frames) frames, and in \(before.lined + after.lined) before and after", "\(face.hidden(of: whole)) points of the film under it",
                ].joined(separator: "; "))
            }
            try await screen.stop()
        } catch { print("FAIL  \(error)"); failed += 1 }
        await source.close()
        report("a film in full screen", failed == 0, "\(failed) failed")
    }
}

@MainActor
private struct Guest {
    let number: Int, app: NSRunningApplication, element: AXElement, home: CGRect

    init(_ source: MovingWindow) async throws {
        let window = try await source.window(), all = AXElement.app(source.app.processIdentifier).elements(kAXWindowsAttribute)
        guard let element = all.first(where: { $0.frame == window.frame }) else { throw BenchError("\(source.name)'s window can't be moved") }
        (number, app, self.element, home) = (Int(window.windowID), source.app, element, window.frame)
    }

    func isCentred(in place: CGRect) -> Bool { element.frame.map { abs($0.midX - place.midX) <= 1 && abs($0.midY - place.midY) <= 1 } ?? false }

    func fit(_ place: CGRect) async throws {
        var size = place.size
        move(to: place.origin)
        element.set(kAXSizeAttribute, AXValueCreate(.cgSize, &size)!)
        let taken = try await settled()
        move(to: CGPoint(x: (place.midX - taken.width / 2).rounded(), y: (place.midY - taken.height / 2).rounded()))
        _ = try await settled()
    }

    private func move(to origin: CGPoint) {
        var origin = origin
        element.set(kAXPositionAttribute, AXValueCreate(.cgPoint, &origin)!)
    }

    private func settled() async throws -> CGRect {
        var last = element.frame ?? .zero, same = 0
        for _ in 0..<100 where same < 3 {
            try await Task.sleep(for: .milliseconds(10))
            let now = element.frame ?? .zero
            (same, last) = (now == last ? same + 1 : 0, now)
        }
        return last
    }
}

@MainActor
private final class Face {
    private let back: NSWindow, front: NSWindow, veil = CALayer(), edge = CALayer(), line: NSView, words = Words(), strip: CGFloat
    private var guest: Guest?
    let place: CGRect
    private(set) var strangers = 0, misplaced = 0, sizes: Set<String> = []

    init(accent: String) {
        let screen = NSScreen.main!, ground = Cover.ground(accent), red = NSColor(srgbRed: ground[0], green: ground[1], blue: ground[2], alpha: 1), size = screen.frame.size
        (back, front) = (Self.window(on: screen, .normal, red), Self.window(on: screen, NSWindow.Level(rawValue: Int(CGShieldingWindowLevel())), .clear))
        let view = NSView(frame: CGRect(origin: .zero, size: size)), top = screen.frame.maxY - screen.visibleFrame.maxY
        strip = max(90, screen.visibleFrame.minY - screen.frame.minY)
        let high = size.height - top - strip, wide = min(size.width * 5 / 6, high * 0.9 * 16 / 9).rounded(), tall = (wide * 9 / 16).rounded()
        place = CGRect(x: ((size.width - wide) / 2).rounded(), y: top + ((high - tall) / 2).rounded(), width: wide, height: tall)
        view.wantsLayer = true
        let roof = CALayer()
        roof.frame = CGRect(x: 0, y: size.height - top, width: size.width, height: top)
        for layer in [roof, edge] {
            layer.backgroundColor = red.cgColor
            view.layer?.addSublayer(layer)
        }
        (veil.frame, veil.backgroundColor, veil.opacity) = (view.bounds, red.cgColor, 0)
        view.layer?.addSublayer(veil)
        line = NSHostingView(rootView: Line(words: words))
        view.addSubview(line)
        front.contentView = view
        reach(strip)
    }

    func hidden(of film: CGRect) -> Int { max(0, Int((edge.frame.height - bar(under: film)).rounded())) }

    func join(over film: CGRect, saying text: String) async {
        words.text = text
        reach(max(56, bar(under: film)))
        (front.alphaValue, veil.opacity) = (0, 0)
        front.orderFrontRegardless()
        await fade(to: 1, in: 0.8)
    }

    func rise(behind guest: Guest, saying text: String, _ mark: (ScreenFilm.Moment) -> Void) async throws {
        words.text = text
        reach(strip)
        (back.alphaValue, front.alphaValue, veil.opacity) = (0, 0, 1)
        back.order(.below, relativeTo: guest.number)
        front.orderFrontRegardless()
        await fade(to: 1, in: 0.8)
        mark(.changing)
        try await seat(guest)
        mark(.steady)
        try await cover(0)
    }

    func change(to guest: Guest, saying text: String, _ mark: (ScreenFilm.Moment) -> Void) async throws -> Int {
        check()
        try await cover(1)
        mark(.changing)
        withAnimation(.easeInOut(duration: 0.4)) { words.text = text }
        let started = ContinuousClock.now
        while NSWorkspace.shared.frontmostApplication != guest.app, ContinuousClock.now - started < .seconds(2) {
            guest.app.activate()
            try await Task.sleep(for: .milliseconds(20))
        }
        let last = self.guest
        try await seat(guest)
        let took = Int((ContinuousClock.now - started).milliseconds)
        mark(.steady)
        try await cover(0)
        if let last { try await last.fit(last.home) }
        return took
    }

    func leave(_ mark: (ScreenFilm.Moment) -> Void = { _ in }) async throws {
        check()
        if let guest {
            try await cover(1, in: 0.12)
            mark(.changing)
            try await guest.fit(guest.home)
            try await Task.sleep(for: .milliseconds(60))
            mark(.moving)
        }
        guest = nil
        await fade(to: 0, in: 0.18)
        [front, back].forEach { $0.orderOut(nil) }
    }

    private func bar(under film: CGRect) -> CGFloat { front.frame.height - film.midY - film.width * 9 / 32 }

    private func reach(_ height: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        edge.frame = CGRect(x: 0, y: 0, width: front.frame.width, height: height)
        CATransaction.commit()
        line.frame = edge.frame
    }

    private func seat(_ guest: Guest) async throws {
        self.guest = guest
        try await guest.fit(place)
        back.order(.below, relativeTo: guest.number)
        try await Task.sleep(for: .milliseconds(60))
        count(guest)
    }

    private func check() {
        guard let guest, let frame = guest.element.frame else { return }
        sizes.insert("\(Int(frame.width)) × \(Int(frame.height))")
        if !guest.isCentred(in: place) { misplaced += 1 }
    }

    private func cover(_ opacity: Float, in seconds: Double = 0.45) async throws {
        CATransaction.begin()
        CATransaction.setAnimationDuration(seconds)
        veil.opacity = opacity
        CATransaction.commit()
        try await Task.sleep(for: .seconds(seconds + 0.05))
    }

    private func fade(to alpha: CGFloat, in seconds: Double) async {
        await NSAnimationContext.runAnimationGroup { context in
            (context.duration, context.timingFunction) = (seconds, CAMediaTimingFunction(name: .easeInEaseOut))
            for window in [back, front] { window.animator().alphaValue = alpha }
        }
    }

    private func count(_ guest: Guest) {
        let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let over = listed.filter { $0[kCGWindowLayer as String] as? Int == 0 }.prefix { $0[kCGWindowNumber as String] as? Int != back.windowNumber }
        strangers = over.count { $0[kCGWindowOwnerPID as String] as? pid_t != guest.app.processIdentifier }
    }

    private static func window(on screen: NSScreen, _ level: NSWindow.Level, _ color: NSColor) -> NSWindow {
        let window = NSPanel(floating: screen.frame.size)
        window.setFrame(screen.frame, display: false)
        (window.level, window.animationBehavior, window.backgroundColor) = (level, .none, color)
        return window
    }
}

@MainActor @Observable
private final class Words { var text = "" }

private struct Line: View {
    let words: Words
    private static let look = Ribbon.Look(thin: 1.5, thick: 4.8, glow: 0.4)

    var body: some View {
        HStack(spacing: 18) {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                Canvas { canvas, size in
                    Ribbon.draw(in: canvas, at: (context.date.timeIntervalSinceReferenceDate * 0.5).truncatingRemainder(dividingBy: 3_600), in: CGRect(origin: .zero, size: size), look: Self.look, ink: .white)
                }
            }
            .frame(width: 150).frame(maxHeight: 62)
            Text(words.text).font(.system(size: 20, weight: .medium)).foregroundStyle(.white).contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private final class ScreenFilm: NSObject, SCStreamOutput, @unchecked Sendable {
    enum Moment { case moving, steady, changing }

    private struct Tally { var frames = 0, flickers = 0, changing = 0, uncovered = 0, color = "" }
    struct Watched { var pictures = 0, stamp = 0, time = 0.0, frames = 0, lined = 0 }

    private let lock = NSLock(), scale = 4, ground: [Int], around: CGRect, strip: CGFloat = 90
    private var moment = Moment.moving, tally = Tally(), seen = Watched(), film: CGRect?, stream: SCStream?

    @MainActor
    init(around place: CGRect, ground: [Double]) async throws {
        (self.around, self.ground) = (place.insetBy(dx: -90, dy: -90), ground.map { Int(($0 * 255).rounded()) })
        super.init()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { throw BenchError("There's no main display") }
        let how = SCStreamConfiguration()
        (how.width, how.height, how.showsCursor, how.pixelFormat) = (display.width / scale, display.height / scale, false, kCVPixelFormatType_32BGRA)
        (how.colorSpaceName, how.minimumFrameInterval) = (CGColorSpace.sRGB, CMTime(value: 1, timescale: 120))
        let stream = SCStream(filter: SCContentFilter(display: display, excludingWindows: []), configuration: how, delegate: nil)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: DispatchQueue(label: "film"))
        try await stream.startCapture()
        self.stream = stream
    }

    var report: (frames: Int, flickers: Int, changing: Int, uncovered: Int, color: String) { lock.withLock { (tally.frames, tally.flickers, tally.changing, tally.uncovered, tally.color) } }
    var watched: Watched { lock.withLock { seen } }
    func look(at film: CGRect) { lock.withLock { (self.film, seen) = (film, Watched()) } }
    func clear() { lock.withLock { (tally, moment) = (Tally(), .moving) } }
    func mark(_ moment: Moment) { lock.withLock { self.moment = moment } }
    @MainActor func stop() async throws { try await stream?.stopCapture() }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, let picture = buffer.imageBuffer else { return }
        let (moment, film) = lock.withLock { (self.moment, self.film) }
        CVPixelBufferLockBaseAddress(picture, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        let base = CVPixelBufferGetBaseAddress(picture)!, wide = CVPixelBufferGetWidth(picture), high = CVPixelBufferGetHeight(picture), row = CVPixelBufferGetBytesPerRow(picture)
        if let film {
            let stamp = MovingWindow.stamp { base.load(fromByteOffset: Int(film.midY) / scale * row + Int(film.minX + film.width * (CGFloat($0) + 0.5) / 16) / scale * 4 + 1, as: UInt8.self) }
            let corner = (0..<3).map { Int(base.load(fromByteOffset: (high - 5) * row + 10 * 4 + 2 - $0, as: UInt8.self)) }
            lock.withLock {
                seen.frames += 1
                if zip(corner, ground).allSatisfy({ abs($0 - $1) <= 4 }) { seen.lined += 1 }
                if stamp != seen.stamp { (seen.pictures, seen.stamp, seen.time) = (seen.pictures + 1, stamp, buffer.presentationTimeStamp.seconds) }
            }
        }
        guard moment != .moving else { return }
        var strange = 0, color = ""
        for y in 4..<(high - Int(strip) / scale - 2) {
            for x in 4..<(wide - 4) {
                let spot = CGPoint(x: x * scale, y: y * scale)
                guard moment == .changing || !around.contains(spot), !(spot.y < 40 && spot.x > CGFloat(wide * scale) * 0.6) else { continue }
                let read = (0..<3).map { Int(base.load(fromByteOffset: y * row + x * 4 + 2 - $0, as: UInt8.self)) }
                if zip(read, ground).contains(where: { abs($0 - $1) > 4 }) { strange += 1 }
                if color.isEmpty { color = String(format: "#%02x%02x%02x", read[0], read[1], read[2]) }
            }
        }
        lock.withLock {
            tally.frames += 1
            tally.color = color
            if moment == .changing { tally.changing += 1; if strange > 0 { tally.uncovered += 1 } } else if strange > 0 { tally.flickers += 1 }
        }
    }
}
