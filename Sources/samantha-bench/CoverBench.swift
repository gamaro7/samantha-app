import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import ScreenCaptureKit

@MainActor
enum CoverBench {
    private struct Pixels {
        private let bytes: [UInt8]
        private static let width = 160

        init(_ image: CGImage) throws {
            let height = max(1, Self.width * image.height / max(1, image.width))
            var bytes = [UInt8](repeating: 0, count: Self.width * height * 4)
            let drawn = bytes.withUnsafeMutableBytes { place in
                CGContext(data: place.baseAddress, width: Self.width, height: height, bitsPerComponent: 8, bytesPerRow: Self.width * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
                    .map { $0.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: height)); return true } ?? false
            }
            guard drawn else { throw BenchError("A picture couldn't be read") }
            self.bytes = bytes
        }

        init(jpeg: Data) throws {
            guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw BenchError("Her picture couldn't be read")
            }
            try self.init(image)
        }

        func difference(to other: Pixels) -> Double {
            guard other.bytes.count == bytes.count else { return 1 }
            var sum = 0
            for index in bytes.indices where index % 4 != 3 { sum += abs(Int(bytes[index]) - Int(other.bytes[index])) }
            return Double(sum) / Double(bytes.count / 4 * 3 * 255)
        }

        var brightest: Double { Double(bytes.indices.lazy.filter { $0 % 4 != 3 }.map { self.bytes[$0] }.max() ?? 255) / 255 }

        func share(near color: [Double], within tolerance: Double) -> Double {
            let pixels = bytes.count / 4
            let near = (0..<pixels).filter { pixel in (0..<3).allSatisfy { abs(Double(bytes[pixel * 4 + $0]) / 255 - color[$0]) <= tolerance } }.count
            return Double(near) / Double(pixels)
        }
    }

    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        try EndToEnd.needScreenRecording()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        let runs = options.int("runs", 3), count = options.int("pictures", 50), shots = options.string("shots", "")
        guard let accent = try Stage.store().profiles.first(where: { $0.id == "samantha" })?.accentColor else { throw BenchError("The Samantha profile is missing") }
        if !options.string("full", "").isEmpty { return try await overFullScreen(runs, accent) }
        if options.string("worn", "") == "true" { return try await worn(accent) }
        let isOffOnly = options.string("off", "") == "yes"
        if !isOffOnly { try EndToEnd.needSamanthaQuit() }
        let fixture = try await EndToEnd.Fixture()
        defer { fixture.end() }
        var touches = 0
        let monitor = InputMonitor { if case .touched = $0 { touches += 1 } }
        let cover = Cover()
        defer {
            cover.lower()
            monitor.isCovered = false
        }
        var failed = 0, worst = 0.0, slowest = Duration.zero
        for round in 1...runs {
            for look in (isOffOnly ? [] : Cover.Look.allCases) + [nil] {
                try await fixture.front()
                let reference = try await Pixels(jpeg: ScreenCapture.picture(hidden: [], longEdge: 320))
                let color = look == .black ? [0.0, 0, 0] : Backdrop.shade(accent), name = look?.rawValue.lowercased() ?? "off"
                let before = reference.share(near: color, within: 0.08)
                touches = 0
                fixture.forget()
                try cover.raise(look, accent: accent)
                monitor.isCovered = true
                try await Task.sleep(for: .milliseconds(500))
                let windows = coverWindows(), seen = try await Pixels(everything()), stopsDrawing = await fixture.saw("out of view")
                let shown = seen.share(near: color, within: 0.08)
                if !shots.isEmpty, round == 1 { try await keep(everything(width: 1_440), as: URL(filePath: shots).appending(path: "cover-\(name).png")) }
                var differences: [Double] = [], shares: [Double] = []
                let started = ContinuousClock.now
                for _ in 0..<count {
                    let picture = try await Pixels(jpeg: ScreenCapture.picture(hidden: [], longEdge: 320))
                    differences.append(picture.difference(to: reference))
                    shares.append(picture.share(near: color, within: 0.08))
                }
                let each = (ContinuousClock.now - started) / count
                slowest = max(slowest, each)
                worst = max(worst, differences.max() ?? 1)
                try await fixture.front()
                guard let pad = AXElement.app(fixture.app.processIdentifier).firstDescendant(where: { $0.role == "AXButton" && $0.label == "Pad" })?.frame else {
                    throw BenchError("The dummy app's Pad button isn't there")
                }
                let middle = CGPoint(x: pad.midX, y: pad.midY)
                fixture.forget()
                key(0, isHers: true)
                let herKey = await fixture.saw("key 0")
                click(middle, isHers: true)
                let herClick = await fixture.saw("pad single")
                fixture.forget()
                key(11, isHers: false)
                let otherKey = await fixture.saw("key 11", within: .seconds(1))
                click(middle, isHers: false)
                let otherClick = await fixture.saw("pad single", within: .seconds(1))
                let touched = touches
                cover.lower()
                monitor.isCovered = false
                try await Task.sleep(for: .milliseconds(300))
                fixture.forget()
                key(8, isHers: false)
                let freed = await fixture.saw("key 8")
                let isHidden = windows == NSScreen.screens.count && shown > (look == .black ? 0.95 : 0.8), isVisible = windows == 0 && shown < before + 0.02
                let passed = (look == nil ? isVisible : isHidden) && !stopsDrawing && monitor.isHolding == false
                    && (differences.max() ?? 1) < 0.03 && (shares.max() ?? 1) < before + 0.02
                    && herKey && herClick && !otherKey && !otherClick && touched == 1 && freed && coverWindows() == 0
                if !passed { failed += 1 }
                _ = report("cover \(name), round \(round)", passed, [
                    "\(windows) of \(NSScreen.screens.count) screens covered, \(percent(shown)) of the screen in the cover's colour as seen; the app behind it \(stopsDrawing ? "stopped" : "went on") drawing",
                    "\(count) of her pictures, \(Int(each.milliseconds)) ms each: \(percent(shares.max() ?? 1)) in the cover's colour at most (\(percent(before)) before), differing from the one before by \(percent(differences.max() ?? 1)) at most",
                    "her key \(herKey ? "reached" : "missed") the app, her click \(herClick ? "reached" : "missed") it",
                    "another key \(otherKey ? "reached" : "was stopped"), another click \(otherClick ? "reached" : "was stopped"), touches reported \(touched)",
                    "after lowering, a key \(freed ? "reached" : "missed") the app",
                ].joined(separator: "; "))
            }
        }
        if !isOffOnly, try await !noticesItsGuardEnded(cover, accent) { failed += 1 }
        try await Task.sleep(for: .seconds(2))
        let guards = running("samantha-guard").count, locked = ScreenLock.isLocked
        _ = report("cover: \(failed) rounds failed", failed == 0 && guards == 0 && !locked,
                   "her pictures differed by \(percent(worst)) at most and took \(Int(slowest.milliseconds)) ms at the slowest; \(guards) guards left running; this Mac \(locked ? "locked" : "stayed unlocked")")
    }

    private static func noticesItsGuardEnded(_ cover: Cover, _ accent: String) async throws -> Bool {
        var isTold = false
        cover.guardEnded = { isTold = true }
        try cover.raise(.black, accent: accent)
        try await Task.sleep(for: .seconds(1))
        running("samantha-guard").forEach { kill($0, SIGKILL) }
        try await Task.sleep(for: .seconds(3))
        cover.lower()
        return report("cover without its guard", isTold, "ending the guard was \(isTold ? "noticed" : "missed")")
    }

    private static func worn(_ accent: String) async throws {
        guard let samantha = NSRunningApplication.runningApplications(withBundleIdentifier: "app.samantha.mac").first else { throw BenchError("Samantha isn't running") }
        let windows = coverWindows(of: samantha.processIdentifier)
        guard windows > 0 else { throw BenchError("Her cover isn't up. Unlock this Mac from a paired device first") }
        let fixture = try await EndToEnd.Fixture()
        defer { fixture.end() }
        let isDrawn = await fixture.saw("on view"), seen = try await Pixels(everything())
        let black = seen.share(near: [0, 0, 0], within: 0.08), colour = seen.share(near: Backdrop.shade(accent), within: 0.08)
        _ = report("cover of the running Samantha", windows == NSScreen.screens.count && isDrawn && (seen.brightest < 0.005 || colour > 0.8), """
            \(windows) of \(NSScreen.screens.count) screens covered, \(percent(max(black, colour))) of the screen in the cover's colour as seen, its brightest spot \(percent(seen.brightest)); \
            the app behind it \(isDrawn ? "goes on" : "stopped") drawing
            """)
    }

    private static func overFullScreen(_ runs: Int, _ accent: String) async throws {
        let folder = URL.temporaryDirectory.appending(path: "samantha-cover-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let film = try await MovingWindow("QuickTime Player", in: folder), cover = Cover()
        var failed = 0
        do {
            try await film.fillScreen()
            for isWindowOpen in [false, true] {
                NSApp.setActivationPolicy(isWindowOpen ? .regular : .accessory)
                try await Task.sleep(for: .seconds(2))
                for round in 1...runs {
                    let before = try await Pixels(everything()).share(near: [0, 0, 0], within: 0.08)
                    try cover.raise(.black, accent: accent)
                    try await Task.sleep(for: .milliseconds(700))
                    let shown = try await Pixels(everything()).share(near: [0, 0, 0], within: 0.08)
                    cover.lower()
                    try await Task.sleep(for: .milliseconds(500))
                    if !report("the cover over an app in full screen, \(isWindowOpen ? "with a window of hers open" : "with no window of hers"), round \(round)", shown > 0.95,
                               "\(percent(shown)) of the screen black, \(percent(before)) before") { failed += 1 }
                }
            }
        } catch { print("FAIL  \(error)"); failed += 1 }
        cover.lower()
        NSApp.setActivationPolicy(.accessory)
        await film.close()
        _ = report("cover over full screen", failed == 0, "\(failed) failed")
    }

    private static func percent(_ share: Double) -> String { String(format: "%.1f%%", share * 100) }

    private static func keep(_ image: CGImage, as file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let out = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw BenchError("Couldn't save \(file.path)") }
        CGImageDestinationAddImage(out, image, nil)
        guard CGImageDestinationFinalize(out) else { throw BenchError("Couldn't save \(file.path)") }
    }

    private static func everything(width: Int = 320) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) else { throw BenchError("There's no main display") }
        let how = SCStreamConfiguration()
        (how.width, how.height, how.showsCursor) = (width, width * display.height / max(1, display.width), false)
        return try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(display: display, excludingWindows: []), configuration: how)
    }

    nonisolated static func coverWindows(of app: pid_t = getpid()) -> Int {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return all.filter { ($0[kCGWindowOwnerPID as String] as? pid_t) == app && ($0[kCGWindowLayer as String] as? Int) == Int(CGShieldingWindowLevel()) }.count
    }

    static func key(_ code: CGKeyCode, isHers: Bool) {
        for isDown in [true, false] { send(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown), isHers: isHers) }
    }

    private static func click(_ point: CGPoint, isHers: Bool) {
        for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
            send(CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left), isHers: isHers)
        }
    }

    private static func send(_ event: CGEvent?, isHers: Bool) {
        if isHers { OwnInput.post(event) } else { event?.post(tap: .cghidEventTap) }
    }

    private static func running(_ name: String) -> [Int32] {
        let search = Process(), out = Pipe()
        (search.executableURL, search.arguments, search.standardOutput) = (URL(filePath: "/usr/bin/pgrep"), ["-x", name], out)
        try? search.run()
        search.waitUntilExit()
        return String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(separator: "\n").compactMap { Int32($0) }
    }
}
