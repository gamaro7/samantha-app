import AppKit
import SamanthaControl
import SamanthaCore

@MainActor
enum GlideBench {
    private static let browsers = ["Safari", "Google Chrome", "Firefox"]
    private static let others = ["TextEdit", "Finder", "Preview", "Terminal", "System Settings", "Podcasts", "Visual Studio Code", "Spotify"]
    private static var failed: [String] = []

    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        try EndToEnd.needScreenRecording()
        try EndToEnd.needSamanthaQuit()
        let site = try await TestSite(), folder = URL.temporaryDirectory.appending(path: "samantha-glide-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { site.close(); try? FileManager.default.removeItem(at: folder) }
        for name in options.string("app", (browsers + others).joined(separator: ",")).split(separator: ",").map(String.init) {
            do { if browsers.contains(name) { try await browse(name, site) } else { try await visit(name, folder) } } catch { report(name, false, "\(error)") }
        }
        print(failed.isEmpty ? "All passed" : "FAILED: \(failed.joined(separator: ", "))")
        if !failed.isEmpty { exit(1) }
    }

    private static func report(_ what: String, _ isFine: Bool, _ how: String) {
        print("\(isFine ? "ok     " : "FAILED ") \(what): \(how)")
        if !isFine { failed.append(what) }
    }

    private static func browse(_ name: String, _ site: TestSite) async throws {
        let browser = try await TestBrowser(name), hand = Hand(browser.app)
        for path in ["/long", "/box"] {
            if path == "/box" { try await browser.press(KeyCombo([.cmd], "t")) }
            _ = await hand.computer.perform([.open(site.address + path)], for: UserRequest("Go to \(site.address + path) in \(name)"))
            try await Task.sleep(for: .seconds(1.5))
            try await hand.point(path == "/box" ? 0.2 : 0.5, 0.4)
            _ = site.takeTraces()
            for (words, seconds, speed) in [("Scroll down slowly.", 2.0, 80.0), ("Faster.", 1.5, 128), ("Scroll up.", 1, -128), ("Scroll right slowly.", 1.5, 80), ("Go to the middle.", 0, 0), ("Scroll to 10%.", 0, 0)] {
                let outcome = try await hand.glide(words, for: seconds)
                try await Task.sleep(for: .milliseconds(800))
                let traces = site.takeTraces(), at = traces.flatMap(\.at), isAcross = words.contains("right"), index = isAcross ? 1 : 2
                guard let trace = traces.last, let first = at.first, let last = at.last else { report("\(name) \(path) \(words)", false, "it didn't move, \(EndToEnd.describe(outcome))"); continue }
                let time = (last[0] - first[0]) / 1_000, way = last[index] - first[index], jumps = zip(at, at.dropFirst()).map { abs($1[index] - $0[index]) }.sorted(), waits = zip(at, at.dropFirst()).map { $1[0] - $0[0] }.sorted()
                let how = String(format: "%.0f px in %.1f s, step %.1f usual %.0f most, wait %.0f ms usual %.0f most", way, time, jumps.isEmpty ? 0 : jumps[jumps.count / 2], jumps.last ?? 0, waits.isEmpty ? 0 : waits[waits.count / 2], waits.last ?? 0)
                if speed == 0 {
                    let share = last[2] / trace.tall * 100, goal = words.contains("middle") ? 50.0 : 10
                    report("\(name) \(path) \(words)", abs(share - goal) < 4, String(format: "at %.1f%%, ", share) + how)
                } else {
                    report("\(name) \(path) \(words)", abs(way / max(time, 0.1) / speed - 1) < 0.3 && abs(time - seconds) < 0.5, how)
                }
            }
        }
        try await browser.close()
    }

    private static func visit(_ name: String, _ folder: URL) async throws {
        let wasOpen = NSWorkspace.shared.runningApplications.contains { $0.localizedName == name }, isCode = name == "Visual Studio Code"
        try open(name, folder)
        let shown = isCode ? "Code" : name
        var front: NSRunningApplication?
        for _ in 0..<80 where front == nil {
            try await Task.sleep(for: .milliseconds(100))
            front = NSWorkspace.shared.frontmostApplication.flatMap { $0.localizedName == shown ? $0 : nil }
        }
        guard let app = front else { throw BenchError("it isn't in front") }
        try await Task.sleep(for: .seconds(isCode || name == "Podcasts" ? 5 : 1.5))
        let hand = Hand(app)
        defer { if !wasOpen || isCode { app.terminate() } }
        try await hand.point(0.6, 0.6)
        try await look(name, hand, isWhole: true)
        if name == "TextEdit" {
            Keys.press(KeyCombo([.cmd, .ctrl], "f"), to: app.processIdentifier)
            try await Task.sleep(for: .seconds(2))
            try await look("TextEdit, full screen", hand)
            Keys.press(KeyCombo([.cmd, .ctrl], "f"), to: app.processIdentifier)
            try await Task.sleep(for: .seconds(2))
            Keys.press(KeyCombo([.cmd], "o"), to: app.processIdentifier)
            try await Task.sleep(for: .seconds(1.5))
            try await look("TextEdit, its Open window", hand)
            Keys.press(KeyCombo([], "esc"), to: app.processIdentifier)
            try await Task.sleep(for: .milliseconds(500))
        }
        if ["TextEdit", "Finder", "Preview", "Terminal"].contains(name) {
            Keys.press(KeyCombo([.cmd], "w"), to: app.processIdentifier)
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    private static func open(_ name: String, _ folder: URL) throws {
        let text = folder.appending(path: "long.txt")
        try Data((1...900).map { "Line \($0) of a long text to scroll through, with a few more words in it." }.joined(separator: "\n").utf8).write(to: text)
        switch name {
        case "TextEdit": try AppProbe.shell("/usr/bin/open", "-a", name, text.path)
        case "Finder": try AppProbe.shell("/usr/bin/open", "/usr/bin")
        case "System Settings": try AppProbe.shell("/usr/bin/open", "x-apple.systempreferences:com.apple.Accessibility-Settings.extension")
        case "Visual Studio Code": try AppProbe.shell("/usr/bin/open", "-na", name, "--args", "--user-data-dir", folder.appending(path: "code").path, "--disable-extensions", "--skip-welcome", "--skip-release-notes", text.path)
        case "Terminal":
            let script = folder.appending(path: "long.command")
            try Data("#!/bin/zsh\ncat '\(text.path)'\nexit\n".utf8).write(to: script)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
            try AppProbe.shell("/usr/bin/open", "-a", name, script.path)
        case "Preview":
            let pages = folder.appending(path: "long.pdf")
            var page = CGRect(x: 0, y: 0, width: 595, height: 842)
            guard let pdf = CGContext(pages as CFURL, mediaBox: &page, nil) else { throw BenchError("The PDF couldn't be made") }
            for number in 0..<20 {
                pdf.beginPDFPage(nil)
                for line in 0..<14 {
                    pdf.setFillColor(NSColor(hue: CGFloat(number * 14 + line) / 280, saturation: 0.6, brightness: 0.7, alpha: 1).cgColor)
                    pdf.fill(CGRect(x: 60, y: 60 + line * 52, width: 200 + line * 18, height: 36))
                }
                pdf.endPDFPage()
            }
            pdf.closePDF()
            try AppProbe.shell("/usr/bin/open", "-a", name, pages.path)
        default: try AppProbe.shell("/usr/bin/open", "-a", name)
        }
    }

    private static func look(_ name: String, _ hand: Hand, isWhole: Bool = false) async throws {
        _ = await hand.computer.perform(.scroll(.up, .end), for: UserRequest("Scroll to the top."))
        try await Task.sleep(for: .milliseconds(400))
        for (words, seconds) in [("Scroll down slowly.", 2.0), ("Much faster.", 1.5), ("Scroll up.", 1.5)] {
            let watching = Task { () -> [Bool] in
                var seen: [Bool] = [], last = try? await hand.shade()
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(120))
                    guard !Task.isCancelled, let now = try? await hand.shade() else { continue }
                    if let last { seen.append(now.change(from: last) > 0.001) }
                    last = now
                }
                return seen
            }
            let outcome = try await hand.glide(words, for: seconds)
            watching.cancel()
            let looks = await watching.value, seen = looks.drop { !$0 }, stopped = [try await hand.shade(), try await hand.shade(after: 400), try await hand.shade(after: 400)]
            let after = zip(stopped, stopped.dropFirst()).map { $1.change(from: $0) }.min() ?? 1
            report("\(name) \(words)", seen.count { $0 } * 10 >= seen.count * 8 && seen.count * 2 > looks.count && after < 0.01, "moving in \(seen.count { $0 }) of \(seen.count) looks after \(looks.count - seen.count) still ones, \(String(format: "%.1f%%", after * 100)) changed after the stop, \(EndToEnd.describe(outcome))")
        }
        guard isWhole else { return }
        for words in ["Go to the middle.", "Scroll to 10%."] {
            let before = try await hand.shade(), start = ContinuousClock.now, outcome = try await hand.glide(words, for: 0), took = Int(start.millisecondsToNow), share = hand.share()
            let goal = words.contains("middle") ? 0.5 : 0.1, change = try await hand.shade().change(from: before)
            report("\(name) \(words)", outcome.isDone ? took < 7_500 && share.map { abs($0 - goal) < 0.04 } ?? (change > 0.01) : share == nil && change < 0.02 && EndToEnd.describe(outcome).contains("I can't tell how long that is"), "\(share.map { String(format: "at %.1f%%", $0 * 100) } ?? String(format: "no scroll bar to read, %.0f%% changed", change * 100)), \(took) ms, \(EndToEnd.describe(outcome))")
        }
    }

    @MainActor private final class Hand {
        let computer = Computer(), app: NSRunningApplication
        private var last: InstantCommand?, at = CGPoint.zero

        init(_ app: NSRunningApplication) { self.app = app }

        private var window: CGRect? { AXElement.app(app.processIdentifier).element(kAXFocusedWindowAttribute)?.frame }

        func point(_ x: Double, _ y: Double) async throws {
            guard let window else { throw BenchError("it has no window") }
            at = CGPoint(x: window.minX + window.width * x, y: window.minY + window.height * y)
            CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: at, mouseButton: .left)?.post(tap: .cghidEventTap)
            try await Task.sleep(for: .milliseconds(100))
        }

        func shade(after milliseconds: Int = 0) async throws -> Shade {
            try await Task.sleep(for: .milliseconds(milliseconds))
            return try await ScreenCapture.shade(of: app.processIdentifier, showing: window ?? .zero, isBrowser: false)
        }

        func share() -> Double? {
            var next = AXElement.app(app.processIdentifier).element(at: at)
            while let element = next {
                if let share = (element.element(kAXVerticalScrollBarAttribute)?.value(kAXValueAttribute) as? NSNumber)?.doubleValue { return share }
                next = element.element(kAXParentAttribute)
            }
            return nil
        }

        func glide(_ words: String, for seconds: Double) async throws -> ActionOutcome {
            let front = NSWorkspace.shared.frontmostApplication
            guard front == app else { throw BenchError("\(front?.localizedName ?? "no app") is in front instead, another copy of it: \(front?.bundleIdentifier == app.bundleIdentifier), closed: \(app.isTerminated)") }
            guard let command = InstantCommand.parse(words)?.resolved(after: last), command.glide != nil else { throw BenchError("“\(words)” doesn't glide") }
            last = command
            let gliding = Task { await computer.perform(command, for: UserRequest(words)) }
            let stopping = Task { if (try? await Task.sleep(for: .seconds(seconds == 0 ? 8 : seconds))) != nil { gliding.cancel() } }
            defer { stopping.cancel() }
            return await gliding.value
        }
    }
}
