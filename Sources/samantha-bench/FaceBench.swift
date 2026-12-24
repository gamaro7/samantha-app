import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SamanthaSession
import ScreenCaptureKit
import SwiftUI

@MainActor
enum FaceBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        try EndToEnd.needScreenRecording()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        let runs = options.int("runs", 3), full = options.string("film", ""), isJob = !options.string("job", "").isEmpty
        guard let samantha = try Stage.store().profiles.first(where: { $0.id == "samantha" }) else { throw BenchError("The Samantha profile is missing") }
        let folder = URL.temporaryDirectory.appending(path: "samantha-face-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let limit = Task {
            try await Task.sleep(for: .seconds(runs * 45 + 60))
            print("FAILED: it took too long")
            exit(1)
        }
        defer { limit.cancel() }
        if !full.isEmpty { return try await film(in: full, runs, samantha.accentColor, folder) }
        if isJob { return try await job(runs, samantha, folder) }
        if !options.string("beside", "").isEmpty { return try await beside(runs, samantha.accentColor, folder) }
        if !options.string("others", "").isEmpty { return try await others(runs, samantha.accentColor, folder) }
        try await change(runs, samantha.accentColor, folder)
    }

    private static func change(_ runs: Int, _ accent: String, _ folder: URL) async throws {
        let film = try await MovingWindow("QuickTime Player", in: folder), page: MovingWindow
        do { page = try await MovingWindow("Google Chrome", in: folder) } catch { await film.close(); throw error }
        var failed = 0
        do {
            let watched = try await Watched(accent), windows = try await [shown(page), shown(film)]
            for round in 1...runs {
                watched.clear()
                var sizes: Set<String> = [], misplaced = 0
                for (window, words) in [(windows[0], "Reading a page"), (windows[1], "Looking at the film"), (windows[0], "Back to the page")] {
                    watched.words.text = words
                    await watched.face.comeUp(with: window)
                    try await Task.sleep(for: .seconds(2))
                    sizes.insert(size(window.frame))
                    if !isCentred(window, in: watched.face.place) { misplaced += 1 }
                }
                await watched.face.leave()
                let isHome = windows.allSatisfy { $0.frame == $0.home }
                let seen = watched.screen.report, passed = seen.flickers == 0 && seen.uncovered == 0 && seen.frames > 100 && sizes.count == 1 && misplaced == 0 && isHome
                if !passed { failed += 1 }
                report("the real window over her red, round \(round)", passed, [
                    seen.summary, "shown at \(sizes.sorted().joined(separator: " and ")), \(misplaced) off the middle", "all red for \(watched.covered.map { "\($0)" }.joined(separator: ", ")) ms at a time",
                    isHome ? "both back at their own size and place" : "NOT BACK: \(windows.map { "\($0.home) is \($0.frame ?? .zero)" })",
                ].joined(separator: "; "))
                try await Task.sleep(for: .seconds(1))
            }
            try await watched.stop()
        } catch { print("FAIL  \(error)"); failed += 1 }
        await film.close()
        await page.close()
        report("face to face", failed == 0, "\(failed) of \(runs) rounds failed")
    }

    private static func desktop() -> NSWindow {
        let window = NSWindow(contentRect: NSScreen.screens[0].visibleFrame, styleMask: .borderless, backing: .buffered, defer: false)
        (window.backgroundColor, window.isReleasedWhenClosed) = (NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1), false)
        window.orderBack(nil)
        return window
    }

    private static func film(in name: String, _ runs: Int, _ accent: String, _ folder: URL) async throws {
        let source = try await MovingWindow(name, in: folder), desktop = Self.desktop()
        var failed = 0
        do {
            let watched = try await Watched(accent), screen = watched.screen, clock = ContinuousClock()
            try await source.fillScreen()
            let film = try await shown(source), whole = film.home, isWhole = { film.fillsScreen && film.frame == whole && source.isFilmFull(film) }
            guard film.isFull, isWhole() else { throw BenchError("the film isn't in full screen") }
            for round in 1...runs {
                try await Task.sleep(for: .seconds(1))
                screen.look(at: whole)
                try await Task.sleep(for: .seconds(3))
                let before = screen.watched
                var since = clock.now
                watched.words.text = "Watching with you"
                await watched.face.comeUp(with: film)
                let rose = Int((clock.now - since).milliseconds), covered = max(0, Int((whole.midY + whole.width * 9 / 32 - watched.face.opening.maxY).rounded()))
                screen.look(at: whole)
                try await Task.sleep(for: .seconds(3))
                let during = screen.watched, isKept = isWhole()
                since = clock.now
                await watched.face.leave()
                let left = Int((clock.now - since).milliseconds)
                screen.look(at: whole)
                try await Task.sleep(for: .seconds(3))
                let after = screen.watched, playsOn = before.pictures > 60 && min(during.pictures, after.pictures) >= before.pictures * 4 / 5
                let passed = isKept && isWhole() && during.lined == during.frames && before.lined + after.lined == 0 && playsOn
                if !passed { failed += 1 }
                report("her line over \(name) in full screen, round \(round)", passed, [
                    "up after \(rose) ms", "the user's screen back after \(left) ms", isKept && isWhole() ? "in full screen all along" : "NOT in full screen all along",
                    "new pictures in 3 s each: \(before.pictures) before, \(during.pictures) with her, \(after.pictures) after",
                    "the film moved on \(source.moved(from: before.stamp, to: after.stamp)) s in \(String(format: "%.1f", after.time - before.time)) s",
                    "her strip there in \(during.lined) of \(during.frames) frames, and in \(before.lined + after.lined) before and after", "\(covered) points of the film under it",
                ].joined(separator: "; "))
            }
            screen.look(at: whole)
            await watched.face.comeUp(with: film)
            try await Task.sleep(for: .seconds(1))
            let kept = screen.watched.bare, other = try await launch("com.apple.calculator")
            try await Task.sleep(for: .seconds(2.5))
            let bare = screen.watched.bare
            await watched.face.leave()
            other.terminate()
            if kept + bare > 0 { failed += 1 }
            report("another app opens over the film", kept + bare == 0, "the desktop behind showed in \(kept) frames before and \(bare) after")
            try await watched.stop()
        } catch { print("FAIL  \(error)"); failed += 1 }
        desktop.close()
        await source.close()
        report("a film in full screen", failed == 0, "\(failed) failed")
    }

    private static func beside(_ runs: Int, _ accent: String, _ folder: URL) async throws {
        guard let second = CGDirectDisplayID.others.first else { throw BenchError("This test needs a second display") }
        let place = CGDisplayBounds(second), source = try await MovingWindow("QuickTime Player", in: folder)
        var failed = 0
        do {
            let watched = try await Watched(accent), camera = try await Camera(on: second, shrunk: 4), red = Backdrop.shade(accent).map { Int(($0 * 255).rounded()) }
            let screen = NSScreen.screens[0].frame.size, line = CGRect(x: screen.width / 2 - 270, y: screen.height / 2 - 120, width: 540, height: 240)
            let pictures = {
                camera.clear()
                try await Task.sleep(for: .seconds(2))
                return camera.times.count / 2
            }
            try await source.move(to: CGPoint(x: place.minX + 200, y: place.minY + 150))
            for round in 1...runs {
                watched.clear()
                let film = try await shown(source)
                await watched.face.comeUp(with: film)
                try await Task.sleep(for: .seconds(2))
                let isShown = isCentred(film, in: watched.face.place), isRed = zip(camera.middle, red).allSatisfy { abs($0 - $1) <= 4 }
                await watched.face.leave()
                let seen = watched.screen.report, passed = place.contains(film.home) && isShown && isRed && seen.flickers == 0 && film.frame == film.home
                if !passed { failed += 1 }
                report("a window from the other display, round \(round)", passed, [
                    seen.summary, isShown ? "shown in the middle of the main display" : "NOT in the middle, at \(film.frame ?? .zero)", isRed ? "the other display all red too" : "the other display NOT red: \(camera.middle)",
                    film.frame == film.home ? "back at its own size and place" : "NOT BACK: \(film.home) is \(film.frame ?? .zero)",
                ].joined(separator: "; "))
                try await Task.sleep(for: .seconds(1))
            }
            try await source.fillScreen()
            let film = try await shown(source)
            guard film.isFull, place.contains(film.home) else { throw BenchError("the film isn't in full screen on the other display: \(film.home)") }
            for round in 1...runs {
                watched.clear()
                let before = try await pictures()
                await watched.face.comeUp(with: film)
                let during = try await pictures(), isKept = film.fillsScreen && film.frame == film.home
                await watched.face.leave()
                let seen = watched.screen.report, after = try await pictures(), passed = isKept && min(before, during, after) > 40 && seen.flickers == 0 && line.contains(seen.odd) && seen.frames > 50
                if !passed { failed += 1 }
                report("a film in full screen on the other display, round \(round)", passed, [
                    seen.summary, "new pictures a second there: \(before) before, \(during) with her, \(after) after", isKept ? "in full screen all along" : "NOT in full screen all along",
                ].joined(separator: "; "))
            }
            try await camera.stop()
            try await watched.stop()
        } catch { print("FAIL  \(error)"); failed += 1 }
        await source.close()
        report("two displays", failed == 0, "\(failed) failed")
    }

    private static func others(_ runs: Int, _ accent: String, _ folder: URL) async throws {
        let page = try await MovingWindow("Google Chrome", in: folder), stranger = try await EndToEnd.Fixture(inFront: false)
        var failed = 0, opened: [NSRunningApplication] = []
        do {
            let watched = try await Watched(accent), face = watched.face
            var guests = [("a page", try await shown(page))]
            for (name, bundle) in [("Calculator", "com.apple.calculator"), ("System Settings", "com.apple.systempreferences")] {
                let app = try await open(bundle)
                opened.append(app)
                guests.append((name, try await shown(app)))
            }
            for round in 1...runs {
                for (name, window) in guests {
                    watched.clear()
                    watched.words.text = "Working in \(name)"
                    await face.comeUp(with: window)
                    try await Task.sleep(for: .seconds(1))
                    let since = ContinuousClock.now
                    stranger.app.activate()
                    let came = await until { NSWorkspace.shared.frontmostApplication == stranger.app }, sent = await until { NSWorkspace.shared.frontmostApplication == window.app }
                    let pushed = Int((ContinuousClock.now - since).milliseconds), taken = window.frame, isCentred = isCentred(window, in: face.place)
                    try await Task.sleep(for: .seconds(1))
                    await face.leave()
                    let seen = watched.screen.report, isHome = window.frame == window.home, passed = isCentred && isHome && seen.flickers == 0 && seen.uncovered == 0 && came && sent
                    if !passed { failed += 1 }
                    report("\(name) with another app's window popping up, round \(round)", passed, [
                        "shown at \(size(taken)), \(isCentred ? "in the middle" : "NOT in the middle")", isHome ? "back at its own size and place" : "NOT BACK: \(window.home) is \(window.frame ?? .zero)",
                        seen.summary, came && sent ? "the other window came and went in \(pushed) ms" : "the other window \(came ? "STAYED" : "never came")",
                    ].joined(separator: "; "))
                    try await Task.sleep(for: .milliseconds(500))
                }
            }
            try await watched.stop()
        } catch { print("FAIL  \(error)"); failed += 1 }
        opened.forEach { $0.terminate() }
        stranger.end()
        await page.close()
        report("windows of every kind", failed == 0, "\(failed) failed")
    }

    private static func isHersInPictures(_ accent: String) async throws -> Bool {
        guard let picture = NSBitmapImageRep(data: try await ScreenCapture.picture(hidden: [])), let edge = picture.colorAt(x: 6, y: picture.pixelsHigh / 2)?.usingColorSpace(.sRGB) else { throw BenchError("no picture") }
        return zip([edge.redComponent, edge.greenComponent, edge.blueComponent], Backdrop.shade(accent)).allSatisfy { abs($0 - $1) < 0.08 }
    }

    private static func job(_ runs: Int, _ samantha: Profile, _ folder: URL) async throws {
        let page = try await MovingWindow("Google Chrome", in: folder), other = try await EndToEnd.Fixture()
        var failed = 0, touches = 0, told: [Bool] = [], calculator: NSRunningApplication?
        func check(_ what: String, _ passed: Bool, _ detail: String = "") {
            if !passed { failed += 1 }
            report(what, passed, detail)
        }
        do {
            let words = Words(), face = FaceToFace(samantha.accentColor) { scene in FaceView(scene, pill: { words.pill }) }, after = 4.0
            var keeper: FaceKeeper?
            let monitor = InputMonitor { event in
                guard case .touched = event else { return }
                touches += 1
                Task { await keeper?.leave() }
            }
            let kept = FaceKeeper(face, { FaceKeeper.Choices(isOn: true, after: after, showsWork: true) }, isAllowed: { !ScreenLock.isLocked })
            keeper = kept
            kept.hold = { on in monitor.isFaceUp = on; return monitor.isHolding }
            kept.tell = { told.append($0) }
            defer { monitor.isFaceUp = false }
            let windows = try await [shown(page), shown(other.app)], status = { (state: Session.State, isWorking: Bool) in
                var status = Session.Status(profile: samantha)
                (status.state, status.isWorking) = (state, isWorking)
                return status
            }
            func shows(_ window: ShownWindow) -> Bool { face.showing == .window && face.window?.number == window.number }
            for round in 1...runs {
                let since = ContinuousClock.now
                let came = await until(seconds: 12) { kept.isUp }
                check("round \(round): she comes up by herself", came, "after \(Int((ContinuousClock.now - since).milliseconds)) ms with \(after) s set")
                await face.settled()
                page.app.activate()
                await kept.follow(status(.thinking, false))
                try await Task.sleep(for: .seconds(1.1))
                await kept.beforeLooking()
                check("just talking shows no window, even when she looks at the screen", face.showing == .her)
                await kept.follow(status(.listening, false))
                await kept.follow(status(.acting, true))
                await kept.beforeLooking()
                check("a quick job shows no window", face.showing == .her)
                try await Task.sleep(for: .seconds(1.1))
                await kept.beforeLooking()
                check("a longer one shows the window she works in", shows(windows[0]), "\(face.showing)")
                await face.settled()
                check("her colour isn’t in the pictures for her AI", try await !isHersInPictures(samantha.accentColor))
                OwnInput.post(CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: 600, y: 500), mouseButton: .left))
                NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, subtype: 99, data1: 0, data2: 0)?.cgEvent?.post(tap: .cghidEventTap)
                try await Task.sleep(for: .milliseconds(300))
                check("her own mouse and the volume keys leave her up", kept.isUp && touches == 0)
                other.app.activate()
                let moved = await until { shows(windows[1]) }
                await face.settled()
                check("moving on to another app shows that one, and she stays in it", moved && NSWorkspace.shared.frontmostApplication == other.app && windows[0].frame == windows[0].home, "\(face.showing)")
                await kept.beforeActing(for: UserRequest("Put it on the left"), isArranging: true)
                let isHome = face.showing == .her && windows[1].frame == windows[1].home
                await kept.beforeLooking()
                check("a window she arranges is in its own place first, then shows again", isHome && shows(windows[1]), "\(face.showing)")
                await kept.wish(.justHer)
                await kept.beforeLooking()
                check("“stop showing it” hides her work until it’s done", face.showing == .her && windows[1].frame == windows[1].home)
                await kept.follow(status(.listening, false))
                check("then it’s just her", face.showing == .her)
                let asked = UserRequest("Show me the page")
                await kept.beforeActing(for: asked)
                page.app.activate()
                kept.acted(for: asked)
                let isShown = await until(seconds: 5) { shows(windows[0]) }
                await face.settled()
                try await Task.sleep(for: .seconds(2.5))
                check("a window that was asked for comes up and stays", isShown && shows(windows[0]), "\(face.showing) of \(face.window?.app.localizedName ?? "nothing")")
                let opening = UserRequest("Open Calculator")
                await kept.beforeActing(for: opening)
                calculator = try await launch("com.apple.calculator")
                let launched = ContinuousClock.now
                kept.acted(for: opening)
                let isOpen = await until(seconds: 10) { face.showing == .window && face.window?.app == calculator }
                let waited = Int((ContinuousClock.now - launched).milliseconds)
                await face.settled()
                try await Task.sleep(for: .seconds(1))
                check("an app that has to open first comes up by itself", isOpen && face.window?.app == calculator, "after \(waited) ms")
                calculator?.terminate()
                let isGone = await until(seconds: 12) { face.window?.app != calculator && !face.isAllCovered }
                check("when it closes, she doesn’t stay behind an empty red", isGone, "\(face.showing) of \(face.window?.app.localizedName ?? "nothing")")
                await kept.follow(status(.listening, false))
                await kept.wish(.show)
                check("“show yourself” takes the window away again", face.showing == .her && windows[0].frame == windows[0].home)
                await kept.wish(.rest)
                await kept.follow(status(.asleep, false))
                check("after a goodbye it’s black", face.showing == .black)
                await kept.follow(status(.listening, false))
                check("her name brings her back", face.showing == .her)
                for _ in 0..<3 {
                    move(by: 10)
                    try await Task.sleep(for: .milliseconds(1_100))
                }
                check("small bumps leave her up", kept.isUp && touches == 0)
                let touched = ContinuousClock.now
                move(by: 40)
                let left = await until { !kept.isUp }, isHeld = monitor.isHolding
                await face.settled()
                check("moving the mouse brings the screen back", left && touches == 1 && windows.allSatisfy { $0.frame == $0.home }, "in \(Int((ContinuousClock.now - touched).milliseconds)) ms")
                let isFreed = await until { !monitor.isHolding }
                check("no key or click reaches an app before her screen is gone", isHeld && isFreed)
                check("the session is told", told == [true, false], "\(told)")
                let coming = Task { await kept.wish(.show) }
                await Task.yield()
                await kept.leave()
                await coming.value
                check("sent away while she comes up, she stays away", !kept.isUp && !monitor.isHolding)
                (touches, told) = (0, [])
            }
        } catch { print("FAIL  \(error)"); failed += 1 }
        calculator?.terminate()
        other.end()
        await page.close()
        report("a conversation face to face", failed == 0, "\(failed) failed")
    }

    private static func move(by distance: Int64) {
        let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: CGEvent(source: nil)?.location ?? .zero, mouseButton: .left)
        event?.setIntegerValueField(.mouseEventDeltaX, value: distance)
        event?.post(tap: .cghidEventTap)
    }

    private static func shown(_ source: MovingWindow) async throws -> ShownWindow { try await shown(source.app) }

    static func shown(_ app: NSRunningApplication) async throws -> ShownWindow {
        try await waitFor("\(app.localizedName ?? "the app")'s window", seconds: 15) { @MainActor in ShownWindow(of: app) }
    }

    private static func open(_ bundle: String) async throws -> NSRunningApplication {
        let app = try await launch(bundle)
        try await Task.sleep(for: .seconds(2))
        return app
    }

    static func launch(_ bundle: String) async throws -> NSRunningApplication {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty else { throw BenchError("Quit \(bundle) first, so that this doesn't touch your windows") }
        guard let place = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else { throw BenchError("\(bundle) isn't on this Mac") }
        return try await NSWorkspace.shared.openApplication(at: place, configuration: NSWorkspace.OpenConfiguration())
    }

    private static func size(_ frame: CGRect?) -> String { frame.map { "\(Int($0.width)) × \(Int($0.height))" } ?? "nothing" }

    private static func isCentred(_ window: ShownWindow, in place: CGRect) -> Bool { window.frame.map { abs($0.midX - place.midX) <= 1 && abs($0.midY - place.midY) <= 1 } ?? false }
}

extension CGDirectDisplayID {
    fileprivate static var others: [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8), count: UInt32 = 0
        CGGetActiveDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).filter { $0 != CGMainDisplayID() }
    }
}

@MainActor @Observable
private final class Words {
    var text = ""
    var pill: Pill? { text.isEmpty ? nil : Pill(.speaking, text) }
}

@MainActor
private final class Watched {
    let words = Words(), face: FaceToFace, screen: ScreenFilm
    private(set) var covered: [Int] = []
    private var following: Task<Void, Never>?

    init(_ accent: String) async throws {
        let words = words
        face = FaceToFace(accent) { scene in FaceView(scene, pill: { words.pill }) }
        screen = try await ScreenFilm(ground: Backdrop.shade(accent))
        face.intruded = { [face] in await face.pushBack() }
        following = Task { [face, screen, weak self] in
            var since: ContinuousClock.Instant?
            while !Task.isCancelled {
                let isCovered = face.isUp && !face.isFading && face.isAllCovered
                screen.keep(clear: face.opening)
                screen.mark(!face.isUp || face.isFading || !isCovered && face.opening.isEmpty ? .moving : isCovered ? .changing : .steady)
                if isCovered { since = since ?? .now } else if let from = since {
                    self?.covered.append(Int((ContinuousClock.now - from).milliseconds))
                    since = nil
                }
                try? await Task.sleep(for: .milliseconds(4))
            }
        }
    }

    func clear() {
        covered = []
        screen.clear()
    }

    func stop() async throws {
        following?.cancel()
        try await screen.stop()
    }
}

private final class ScreenFilm: @unchecked Sendable {
    enum Moment { case moving, steady, changing }

    private struct Tally { var frames = 0, flickers = 0, changing = 0, uncovered = 0, color = "", odd = CGRect.null, late: [Int] = [] }
    struct Watched { var pictures = 0, stamp = 0, time = 0.0, frames = 0, lined = 0, bare = 0 }

    private let lock = NSLock(), scale = 4, ground: [Int], strip: CGFloat = 90
    private var moment = Moment.moving, since = 0.0, tally = Tally(), seen = Watched(), film: CGRect?, filming: Filming?, around = CGRect.zero

    struct Report {
        let frames: Int, flickers: Int, changing: Int, uncovered: Int, color: String, odd: CGRect, late: [Int]
        var summary: String {
            "\(frames) frames while she was up, \(flickers) with anything but red around the window; \(changing) frames all covered, \(uncovered) not all red\(odd.isNull ? "" : ", inside \(odd), \(late.map { "\($0)" }.joined(separator: ", ")) ms after a change"); her red reads \(color)"
        }
    }

    @MainActor
    init(ground: [Double]) async throws {
        self.ground = ground.map { Int(($0 * 255).rounded()) }
        filming = try await Filming(shrunk: scale) { [weak self] in self?.read($0) }
    }

    var report: Report { lock.withLock { Report(frames: tally.frames, flickers: tally.flickers, changing: tally.changing, uncovered: tally.uncovered, color: tally.color, odd: tally.odd, late: tally.late) } }
    var watched: Watched { lock.withLock { seen } }
    func look(at film: CGRect) { lock.withLock { (self.film, seen) = (film, Watched()) } }
    func clear() { lock.withLock { (tally, moment) = (Tally(), .moving) } }
    func keep(clear hole: CGRect) { lock.withLock { around = hole } }
    func mark(_ moment: Moment) { lock.withLock { if moment != self.moment { (self.moment, since) = (moment, CACurrentMediaTime()) } } }
    @MainActor func stop() async throws { try await filming?.stop() }

    private func read(_ picture: Picture) {
        let (moment, since, film, around) = lock.withLock { (self.moment, self.since, self.film, self.around.insetBy(dx: -CGFloat(scale) * 2, dy: -CGFloat(scale) * 2)) }
        let base = picture.base, wide = picture.wide, high = picture.high, row = picture.row
        if let film {
            let stamp = MovingWindow.stamp { base.load(fromByteOffset: Int(film.midY) / scale * row + Int(film.minX + film.width * (CGFloat($0) + 0.5) / 16) / scale * 4 + 1, as: UInt8.self) }
            let isBare = [0.2, 0.5, 0.8].contains { across in
                let spot = base.advanced(by: Int(film.midY) / scale * row + Int(film.width * across) / scale * 4)
                return spot.load(as: UInt8.self) > 200 && spot.load(fromByteOffset: 1, as: UInt8.self) < 60 && spot.load(fromByteOffset: 2, as: UInt8.self) > 200
            }
            let corner = (0..<3).map { Int(base.load(fromByteOffset: (high - 5) * row + 10 * 4 + 2 - $0, as: UInt8.self)) }
            lock.withLock {
                seen.frames += 1
                if isBare { seen.bare += 1 }
                if zip(corner, ground).allSatisfy({ abs($0 - $1) <= 4 }) { seen.lined += 1 }
                if stamp != seen.stamp { (seen.pictures, seen.stamp, seen.time) = (seen.pictures + 1, stamp, picture.time) }
            }
        }
        guard moment != .moving else { return }
        var odd = CGRect.null, color = ""
        for y in 4..<(high - Int(strip) / scale - 2) {
            for x in 4..<(wide - 4) {
                let spot = CGPoint(x: x * scale, y: y * scale)
                guard moment == .changing || !around.contains(spot), !(spot.y < 40 && spot.x > CGFloat(wide * scale) * 0.6) else { continue }
                let read = (0..<3).map { Int(base.load(fromByteOffset: y * row + x * 4 + 2 - $0, as: UInt8.self)) }
                if zip(read, ground).contains(where: { abs($0 - $1) > 4 }) { odd = odd.union(CGRect(origin: spot, size: CGSize(width: scale, height: scale))) }
                if color.isEmpty { color = String(format: "#%02x%02x%02x", read[0], read[1], read[2]) }
            }
        }
        lock.withLock {
            tally.frames += 1
            tally.color = color
            tally.odd = tally.odd.union(odd)
            if !odd.isNull, tally.late.count < 8 { tally.late.append(Int((CACurrentMediaTime() - since) * 1_000)) }
            if moment == .changing { tally.changing += 1; if !odd.isNull { tally.uncovered += 1 } } else if !odd.isNull { tally.flickers += 1 }
        }
    }
}
