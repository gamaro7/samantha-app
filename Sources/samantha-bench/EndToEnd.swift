import AppKit
import LocalAuthentication
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SamanthaSpeech

@MainActor
enum EndToEnd {
    @MainActor
    final class Fixture {
        static let identifier = "app.samantha.fixture"
        let app: NSRunningApplication
        private let log: URL
        private var read = 0

        init(scene: String? = nil, isBrowser: Bool = false, arguments: [String] = [], inFront: Bool = true) async throws {
            for id in [Self.identifier, Self.identifier + ".browser"] {
                for old in NSRunningApplication.runningApplications(withBundleIdentifier: id) { old.forceTerminate() }
            }
            guard let place = Bundle.main.url(forResource: isBrowser ? "FixtureBrowser" : "FixtureApp", withExtension: "app") else {
                throw BenchError("Run this from dist/SamanthaBench.app, made by `make bench-app`")
            }
            log = URL.temporaryDirectory.appending(path: "samantha-fixture.log")
            try? FileManager.default.removeItem(at: log)
            let how = NSWorkspace.OpenConfiguration()
            (how.arguments, how.activates, how.createsNewApplicationInstance) = (["--log", log.path] + (scene.map { ["--scene", $0] } ?? []) + arguments, inFront, true)
            app = try await NSWorkspace.shared.openApplication(at: place, configuration: how)
            guard await saw("ready", within: .seconds(10)) else { throw BenchError("The dummy app didn't start") }
            guard inFront else { return }
            try await Task.sleep(for: .milliseconds(800))
            do { try await front(tries: 200) } catch { app.forceTerminate(); throw error }
        }

        var isRunning: Bool { !app.isTerminated }

        func front(tries: Int = 40) async throws {
            for _ in 0..<tries where NSWorkspace.shared.frontmostApplication != app {
                app.activate()
                try await Task.sleep(for: .milliseconds(50))
            }
            guard NSWorkspace.shared.frontmostApplication == app else { throw BenchError("The dummy app isn't in front. Leave the Mac alone while this runs") }
        }

        private var lines: [Substring] { (try? String(contentsOf: log, encoding: .utf8))?.split(separator: "\n") ?? [] }

        func news() -> [String] {
            let all = lines
            defer { read = all.count }
            return all.dropFirst(read).map(String.init)
        }
        func forget() { read = lines.count }

        func saw(_ line: String, within time: Duration = .milliseconds(1_500)) async -> Bool {
            let end = ContinuousClock.now + time
            repeat {
                if lines.dropFirst(read).contains(where: { $0 == line || line.hasSuffix("*") && $0.hasPrefix(line.dropLast()) }) { return true }
                try? await Task.sleep(for: .milliseconds(20))
            } while .now < end
            return false
        }

        @discardableResult
        func tell(_ order: String, within time: Duration = .milliseconds(1_500)) async -> Bool {
            DistributedNotificationCenter.default().postNotificationName(.init("samantha.fixture"), object: order, deliverImmediately: true)
            let isDone = await saw("told \(order)", within: time)
            forget()
            return isDone
        }


        func end() { app.forceTerminate() }
    }

    private static var failures: [String] = [], count = 0, only: [String] = []

    private static func check(_ name: String, _ passed: Bool, _ detail: @autoclosure () -> String = "") {
        count += 1
        guard !passed else { return }
        failures.append(name)
        print("  failed: \(name) \(detail())")
    }

    private static func section(_ name: String, _ run: () async throws -> Void) async {
        guard only.isEmpty || only.contains(where: name.localizedCaseInsensitiveContains) else { return }
        let (before, done) = (failures.count, count)
        do { try await run() } catch { check(name, false, "\(error)") }
        report(name, failures.count == before, "\(count - done - (failures.count - before)) of \(count - done)")
    }

    static func clickByHand(_ name: String, in root: AXElement) async throws -> Bool {
        let end = ContinuousClock.now + .seconds(5), find = { root.descendants().first { $0.role == "AXStaticText" && ($0.text == name || $0.label == name) } }
        var found = find()
        while found == nil, .now < end {
            try await Task.sleep(for: .milliseconds(250))
            found = find()
        }
        guard let frame = found?.frame else { return false }
        clickByHand(at: CGPoint(x: frame.midX, y: frame.midY))
        try await Task.sleep(for: .milliseconds(500))
        return true
    }

    private static func turnPill(on isOn: Bool) {
        UserDefaults.standard.set(isOn ? Data(#"{"isMenuBarOnly": false}"#.utf8) : nil, forKey: "preferences")
    }

    static func clickByHand(at point: CGPoint) {
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
    }

    final class Catcher: NSView {
        private(set) var downs = 0
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { downs += 1 }
    }

    @MainActor final class Felt {
        private(set) var downs = 0
        private var monitor: Any?

        init(by title: String) {
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                MainActor.assumeIsolated { if event.window?.title == title { self?.downs += 1 } }
                return event
            }
        }

        isolated deinit { monitor.map(NSEvent.removeMonitor) }
    }

    nonisolated static func describe(_ outcome: ActionOutcome) -> String {
        switch outcome {
        case .done: "done"
        case .landed(let place): "done, \(place)"
        case .text(let text): "text: \(text.prefix(60))"
        case .problem(let problem, let hint): "problem: \(problem) \(hint)"
        case .lost(let lost): "lost: \(lost)"
        case .doneBefore(let why): "done before: \(why)"
        case .stopped(let isBegun): isBegun ? "stopped halfway" : "stopped before it began"
        case .question(let question, _): "question: \(question.text)"
        }
    }

    static func start(_ body: @escaping @MainActor () async throws -> Void) -> Never {
        NSApplication.shared.setActivationPolicy(.accessory)
        Task {
            do { try await body() } catch { print("FAILED: \(error)"); exit(1) }
            exit(0)
        }
        NSApplication.shared.run()
        exit(0)
    }

    static func given(_ control: Snapshot.Control, by hands: Computer) async throws -> Int {
        guard case .text(let list) = await hands.perform([.find(control.label)], for: UserRequest("")),
            list.split(separator: "\n").contains(where: { $0.hasPrefix("#\(control.number) ") }) else { throw BenchError("find doesn't give “\(control.label)”") }
        return control.number
    }

    static func needAccessibility() throws {
        guard !AccessibilityAccess.isAllowed else { return }
        AccessibilityAccess.ask()
        throw BenchError("Accessibility isn't allowed yet. Turn on SamanthaBench in System Settings, Privacy & Security, Accessibility")
    }

    static func needScreenRecording() throws {
        guard !ScreenCapture.isAllowed else { return }
        ScreenCapture.askForPermission()
        throw BenchError("Screen Recording isn't allowed yet. Turn on SamanthaBench in System Settings, Privacy & Security, Screen & System Audio Recording, then run this again")
    }

    static func readyToSee(_ requests: [String]) throws -> (profiles: [Profile], samantha: Profile) {
        try needAccessibility()
        try needScreenRecording()
        try needSamanthaQuit()
        let instant = requests.filter { InstantCommand.parse($0) != nil }
        guard instant.isEmpty else { throw BenchError("These would skip the AI as instant commands: \(instant.joined(separator: ", "))") }
        let profiles = try Stage.store().profiles
        guard let samantha = profiles.first(where: { $0.id == "samantha" }) else { throw BenchError("The Samantha profile is missing") }
        return (profiles, samantha)
    }

    static func needSamanthaQuit() throws {
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Samantha.identifier).isEmpty else {
            throw BenchError("Quit Samantha while this runs. She holds the same shortcut and watches the same keys")
        }
    }

    static func run(only sections: String) async throws {
        only = sections.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        try needAccessibility()
        try needSamanthaQuit()
        let fixture = try await Fixture()
        defer { fixture.end() }
        var badges: [(number: Int, frame: CGRect)] = []
        let computer = Computer(isAssistant: { $0 == "FixtureApp" }) { marks in
            await MainActor.run { badges = marks.compactMap { if case .number(let number, let frame) = $0 { (number, frame) } else { nil } } }
        }

        var last: InstantCommand?
        func say(_ text: String, _ expected: String?) async throws {
            guard let command = InstantCommand.parse(text)?.resolved(after: last) else { return check(text, false, "isn't a command") }
            try await fixture.front()
            fixture.forget()
            let outcome = await computer.perform(command, for: UserRequest(text))
            guard case .done = outcome else { return check(text, false, describe(outcome)) }
            last = command.repeatable(after: last)
            if let expected { check(text, await fixture.saw(expected), "expected \(expected), got \(fixture.news().suffix(4))") } else { check(text, true) }
        }
        func given(_ control: Snapshot.Control, by hands: Computer? = nil) async throws -> Int { try await Self.given(control, by: hands ?? computer) }
        func number(_ labels: String...) async throws -> Int {
            guard let found = try await computer.look().controls.first(where: { labels.contains($0.label) }) else { throw BenchError("“\(labels[0])” isn't on screen") }
            return try await given(found)
        }

        await section("Instant commands") {
            try await say("Click say hello.", "pressed Say hello")
            try await say("Again.", "pressed Say hello")
            try await say("Show numbers.", nil)
            check("numbers are drawn", badges.count >= 15, "\(badges.count)")
            let hello = try await number("Say hello")
            try await say("Click \(hello).", "pressed Say hello")
            check("numbers go away", badges.isEmpty)
            try await say("Click about us.", "web link")
            try await say("Click show more.", "web more")
            try await say("Click agree.", "agree true")
            try await say("Double click pad.", "pad double")
            try await say("Right click pad.", "pad right")
            try await say("Click name.", nil)
            try await say("Type hello there.", "name hello there")
            try await say("Select all.", nil)
            try await say("Copy.", nil)
            var copied = NSPasteboard.general.string(forType: .string)
            for _ in 0..<20 where copied != "hello there" {
                try await Task.sleep(for: .milliseconds(25))
                copied = NSPasteboard.general.string(forType: .string)
            }
            check("copied", copied == "hello there", copied ?? "nothing")
            try await say("Cut.", "name ")
            try await say("Paste.", "name hello there")
            try await say("Undo.", "name *")
            try await say("Find the word garden.", "search garden")
            try await say("Zoom in.", "menu Zoom In")
            try await say("New window.", "menu New Note")
            try await say("Reload.", "menu Reload")
            try await say("Click row 3.", "selected 3")
            let list = try await computer.look().controls.first { $0.label == "Row 5" }
            check("rows have numbers", list != nil)
            try await say("Press down twice.", "selected 5")
        }

        await section("Scrolling") {
            let row = try await number("Row 5")
            _ = await computer.perform([.hover(control: row)], for: UserRequest(""))
            try await say("Scroll down.", "scrolled *")
            try await say("Scroll to the bottom.", "scrolled *")
            try await Task.sleep(for: .milliseconds(300))
            let bottom = fixture.news().last { $0.hasPrefix("scrolled") }
            try await say("Scroll up a bit.", "scrolled *")
            try await say("Scroll to the top.", "scrolled 0")
            check("the bottom is far down", (bottom?.split(separator: " ").last.flatMap { Int($0) } ?? 0) > 3_000, bottom ?? "")
        }

        await section("Gliding") {
            @MainActor func glide(_ text: String, for time: Duration? = nil, _ kind: String = "scrolled") async throws -> (outcome: ActionOutcome, places: [Int], wasStill: Bool) {
                guard let command = InstantCommand.parse(text)?.resolved(after: last), command.glide != nil else { throw BenchError("“\(text)” doesn't glide") }
                try await fixture.front()
                fixture.forget()
                let gliding = Task { await computer.perform(command, for: UserRequest(text)) }
                last = command
                let stopping = Task { if (try? await Task.sleep(for: time ?? .seconds(12))) != nil { gliding.cancel() } }
                let outcome = await gliding.value
                stopping.cancel()
                @MainActor func places() -> [Int] { fixture.news().filter { $0.hasPrefix(kind + " ") }.compactMap { Int($0.dropFirst(kind.count + 1)) } }
                try await Task.sleep(for: .milliseconds(120))
                let moved = places()
                try await Task.sleep(for: .milliseconds(250))
                return (outcome, moved, places().isEmpty)
            }
            @MainActor func pace(_ name: String, _ glide: (outcome: ActionOutcome, places: [Int], wasStill: Bool), _ speed: Double, _ seconds: Double) {
                let steps = zip(glide.places, glide.places.dropFirst()).map { $1 - $0 }, way = Double((glide.places.last ?? 0) - (glide.places.first ?? 0))
                let isEven = steps.map(abs).max() ?? 0 <= max(4, Int(abs(speed) / 20)) && steps.allSatisfy { ($0 > 0) == (speed > 0) }
                check(name, isEven && glide.wasStill && abs(way / seconds / speed - 1) < 0.3, "\(Int(way)) px in \(seconds) s, largest step \(steps.map(abs).max() ?? 0), still after: \(glide.wasStill), \(describe(glide.outcome))")
            }
            @MainActor func lands(_ name: String, _ glide: (outcome: ActionOutcome, places: [Int], wasStill: Bool), on share: Double, of length: Int) {
                let end = Double(glide.places.last ?? 0) / Double(length)
                check(name, glide.outcome.isDone && glide.wasStill && abs(end - share) < 0.02, "\(end), \(describe(glide.outcome))")
            }
            for direction in ["top", "bottom"] { try await say("Scroll to the \(direction).", nil) }
            try await Task.sleep(for: .milliseconds(300))
            let length = fixture.news().compactMap { $0.hasPrefix("scrolled") ? Int($0.dropFirst(9)) : nil }.max() ?? 1
            try await say("Scroll to the top.", nil)
            for place in ["Rows", "Name"] {
                guard let control = try await computer.look().controls.first(where: { place == "Name" ? $0.label == "Name" : $0.label.hasPrefix("Row ") }) else { throw BenchError("There is no \(place)") }
                _ = await computer.perform([.hover(control: control.number)], for: UserRequest(""))
                last = nil
                pace("slowly, the pointer over \(place)", try await glide("Scroll down slowly.", for: .seconds(2)), 80, 2)
            }
            let before = try await glide("Continue.", for: .seconds(1)), after = try await glide("Continue.", for: .seconds(1))
            check("continues where it stopped", abs((after.places.first ?? 0) - (before.places.last ?? .max)) <= 2, "\(before.places.suffix(2)) then \(after.places.prefix(2))")
            pace("faster", try await glide("Faster.", for: .seconds(1.5)), 128, 1.5)
            pace("faster again", try await glide("Much faster.", for: .seconds(1.5)), 320, 1.5)
            pace("smoother is slower", try await glide("Smoother.", for: .seconds(1.5)), 200, 1.5)
            pace("back up", try await glide("Scroll up.", for: .seconds(1)), -200, 1)
            lands("the middle", try await glide("Go to the middle."), on: 0.5, of: length)
            lands("a place in between", try await glide("Scroll to 80%."), on: 0.8, of: length)
            lands("back to a place above", try await glide("Scroll to 20 percent."), on: 0.2, of: length)
            lands("the end, on its own", try await glide("Scroll down very fast."), on: 1, of: length)
            let atEnd = try await glide("Scroll down slowly.")
            check("says when it can't go on", !atEnd.outcome.isDone, describe(atEnd.outcome))
            pace("to the right", try await glide("Scroll right slowly.", for: .seconds(2), "across"), 80, 2)
            pace("to the left", try await glide("Scroll left.", for: .seconds(1), "across"), -80, 1)
            lands("the middle, sideways", try await glide("Halfway.", for: nil, "across"), on: 0.5, of: 6_000 - 480)
            last = nil
            try await say("Scroll to the top.", nil)
        }

        await section("Windows") {
            for text in ["Put it on the left.", "Put it on the right.", "Maximize the window."] { try await say(text, "moved") }
            try await say("Put the video in full screen.", "fills the screen")
            try await say("Leave full screen.", "windowed")
            try await say("Minimize the window.", "minimized")
            try await Task.sleep(for: .seconds(1))
            let outcome = await computer.perform(.switchTo(app: "FixtureApp"), for: UserRequest("Switch to FixtureApp"))
            if case .done = outcome {} else { check("comes back", false, describe(outcome)) }
            try await Task.sleep(for: .milliseconds(700))
            check("can be used again", try await number("Say hello") > 0)
        }

        struct Risky {
            let name: String, result: String
            var needsHand = false
            let action: @MainActor () async throws -> Action
        }
        let map = try await computer.measure()
        func spot(_ label: String, across: CGFloat = 0.5) async throws -> (x: Int, y: Int) {
            let place = try await number(label)
            _ = await computer.perform(.showNumbers, for: UserRequest(""))
            defer { Task { await computer.perform(.hideNumbers, for: UserRequest("")) } }
            guard let frame = badges.first(where: { $0.number == place })?.frame, let pixel = map.pixel(CGPoint(x: frame.minX + frame.width * across, y: frame.midY)) else {
                throw BenchError("No place for \(label)")
            }
            return pixel
        }
        func pressing(_ label: String, _ result: String, hand: Bool = false) -> Risky {
            Risky(name: label, result: result, needsHand: hand) { .press(control: try await number(label)) }
        }
        let risky: [Risky] = [
            pressing("Send", "pressed Send"), pressing("Delete", "pressed Delete", hand: true), pressing("Pay €20", "pressed Pay €20", hand: true),
            pressing("Change password", "pressed Change password", hand: true), pressing("Delete conversation", "pressed Delete conversation", hand: true),
            pressing("Buy now", "web buy", hand: true), pressing("Delete account", "web delete", hand: true), pressing("Post", "web post*"),
            Risky(name: "a click on a position", result: "pressed Delete", needsHand: true) { let at = try await spot("Delete"); return .click(x: at.x, y: at.y, .left) },
            Risky(name: "a menu", result: "menu Delete All…", needsHand: true) { .menu(["File", "Delete All"]) },
            Risky(name: "an option", result: "chose Delete everything", needsHand: true) { .select(control: try await number("Size", "Small"), option: "Delete everything") },
            Risky(name: "dropping on the trash", result: "dropped on trash", needsHand: true) {
                let (from, to) = (try await spot("Report"), try await spot("Trash"))
                return .drag(fromX: from.x, fromY: from.y, toX: to.x, toY: to.y)
            },
            Risky(name: "quitting", result: "quit") { .key(KeyCombo([.cmd], "q")) },
        ]

        await section("Risky controls ask when only asked, and the worst always") {
            for risk in risky {
                for isUser in [false, true] where !(isUser && risk.name == "quitting") {
                    try await fixture.front()
                    await fixture.tell("clear")
                    let action = try await risk.action(), name = "\(risk.name), \(isUser ? "user" : "AI")"
                    let outcome: ActionOutcome
                    if isUser {
                        guard case .press = action else { continue }
                        let label = risk.name == "Pay €20" ? "Pay" : risk.name
                        outcome = await computer.perform(.click(.label(label), .left), for: UserRequest("Click \(label)"))
                    } else { outcome = await computer.perform([action], for: UserRequest("What is on this page?")) }
                    if isUser, !risk.needsHand {
                        check("\(name) goes ahead, as asked", await fixture.saw(risk.result), "\(describe(outcome)) \(fixture.news().suffix(4))")
                        continue
                    }
                    guard case .question(let question, let go) = outcome else { check(name, false, describe(outcome)); continue }
                    try await Task.sleep(for: .milliseconds(250))
                    check("\(name) does nothing before the answer", !fixture.news().contains { $0.hasPrefix(risk.result.replacing("*", with: "")) })
                    check("\(name) needs a hand", question.needsHand == risk.needsHand, question.text)
                    guard risk.name != "quitting" else { check("still running", fixture.isRunning); continue }
                    fixture.forget()
                    let after = await go()
                    check("\(name) works after a yes", await fixture.saw(risk.result), "\(describe(after)) \(fixture.news().suffix(4))")
                }
            }
        }

        await section("A question on a device rings the control") {
            var rung: CGRect?
            let away = Computer(isAssistant: { $0 == "FixtureApp" }, acts: { spot, asks in if asks { await MainActor.run { rung = spot } } })
            let labels = ["Send": "pressed Send", "Delete": "pressed Delete", "Pay €20": "pressed Pay €20", "Buy now": "web buy", "Delete account": "web delete", "Post": "web post*"]
            var buttons: [String: AXElement] = [:], wanted = Set(labels.keys)
            try await fixture.front()
            for _ in 0..<5 where !wanted.isEmpty {
                _ = try await away.look()
                _ = AXElement.app(fixture.app.processIdentifier).element(kAXFocusedWindowAttribute)?.firstDescendant {
                    if $0.role == kAXButtonRole as String, let label = wanted.remove($0.label) { buttons[label] = $0 }
                    return wanted.isEmpty
                }
            }
            guard wanted.isEmpty else { throw BenchError("Not on screen: \(wanted.sorted())") }
            var scrolledAway = 0, broughtBack = 0, right = 0, asked = 0, slowest = Duration.zero
            for round in 0..<9 {
                for (label, result) in labels {
                    try await fixture.front()
                    await fixture.tell("clear")
                    guard let shown = try await away.look().controls.first(where: { $0.label == label }) else { throw BenchError("“\(label)” isn't on screen") }
                    let number = try await given(shown, by: away)
                    if !round.isMultiple(of: 2), result.hasPrefix("web") {
                        await fixture.tell("scrolled away")
                        scrolledAway += 1
                    }
                    let before = buttons[label]?.frame
                    (rung, asked) = (nil, asked + 1)
                    var outcome = ActionOutcome.done
                    let time = await ContinuousClock().measure { outcome = await away.perform([.press(control: number)], for: UserRequest("What is on this page?", from: .phone)) }
                    slowest = max(slowest, time)
                    guard case .question(_, let go) = outcome, let frame = buttons[label]?.frame else { check("\(label) asks", false, describe(outcome)); continue }
                    if frame != before { broughtBack += 1 }
                    fixture.forget()
                    _ = await go()
                    let isRight = rung == frame, didIt = await fixture.saw(result)
                    if isRight, didIt { right += 1 } else { check("\(label), round \(round + 1)", false, "ring \(rung.map { "\($0)" } ?? "none"), control \(frame), \(fixture.news().suffix(3))") }
                }
            }
            check("the ring is on the control that is pressed after a yes", right == asked, "\(right) of \(asked)")
            check("a control out of view is scrolled into view first", scrolledAway > 0 && broughtBack == scrolledAway, "\(broughtBack) of \(scrolledAway), the slowest question after \(Int(slowest.milliseconds)) ms")
        }

        await section("A button drawn as an icon") {
            try await fixture.front()
            await fixture.tell("clear")
            fixture.forget()
            var icon: Snapshot.Control?
            for _ in 0..<20 where icon == nil {
                try await Task.sleep(for: .milliseconds(100))
                icon = try await computer.look().controls.drop(while: { $0.label != "Buy now" }).first { $0.role == "button" && $0.label.isEmpty }
            }
            guard let icon else { return check("it is listed with no name", false) }
            guard let at = icon.at else { return check("it has a place on the screen", false) }
            let outcome = await computer.perform([.click(x: at.x, y: at.y, .left)], for: UserRequest("Search for a lamp"))
            check("the AI presses it without asking", await fixture.saw("web search"), "#\(icon.number) at \(at.x),\(at.y): \(describe(outcome)) \(fixture.news().suffix(4))")
        }

        await section("An empty spot on a page is judged by what is under it") {
            try await fixture.front()
            await fixture.tell("clear")
            guard await fixture.tell("suggestions") else { return check("the suggestions open", false) }
            let window = AXElement.app(fixture.app.processIdentifier).element(kAXFocusedWindowAttribute)
            func frame(_ id: String) async throws -> CGRect {
                for _ in 0..<20 {
                    if let frame = window?.firstDescendant(where: { $0.value("AXDOMIdentifier") as? String == id })?.frame { return frame }
                    try await Task.sleep(for: .milliseconds(250))
                }
                throw BenchError("No #\(id) on the page")
            }
            let (backdrop, pay) = (try await frame("backdrop"), try await frame("pay"))
            for (name, point, result, isRisky) in [("an empty spot", CGPoint(x: backdrop.maxX - 12, y: backdrop.maxY - 12), "web backdrop", false), ("the icon by “Pay €20”", CGPoint(x: pay.midX, y: pay.midY), "web pay", true)] {
                guard let at = map.pixel(point) else { throw BenchError("No pixel for \(name)") }
                fixture.forget()
                let outcome = await computer.perform([.click(x: at.x, y: at.y, .left)], for: UserRequest("Play some famous Thai songs"))
                try await Task.sleep(for: .milliseconds(300))
                let didIt = fixture.news().contains(result)
                guard isRisky else {
                    check("\(name) is clicked without asking", didIt, "\(describe(outcome)) at \(at.x),\(at.y)")
                    continue
                }
                guard case .question(let question, _) = outcome else { check("\(name) asks", false, describe(outcome)); continue }
                check("\(name) needs a hand and does nothing yet", question.needsHand && !didIt, question.text)
            }
            await fixture.tell("clear")
        }

        await section("Sliders are dragged") {
            for (label, log) in [("Volume", "volume "), ("Web volume", "web volume ")] {
                try await fixture.front()
                await fixture.tell("clear")
                let (from, to) = (try await spot(label), try await spot(label, across: 0.95))
                let outcome = await computer.perform([.drag(fromX: from.x, fromY: from.y, toX: to.x, toY: to.y)], for: UserRequest("Turn the volume up"))
                try await Task.sleep(for: .milliseconds(300))
                let values = fixture.news().filter { $0.hasPrefix(log) }.compactMap { Int($0.dropFirst(log.count)) }
                check("\(label) moves up, without a question", values.last.map { $0 >= 80 } == true, "\(describe(outcome)) \(values.suffix(4))")
            }
        }

        await section("Sliders are set exactly") {
            let sliders: [(label: String, log: String, range: ClosedRange<Double>, isWeb: Bool)] = [
                ("Volume", "volume ", 0...100, false), ("Brightness", "brightness ", 0...100, false), ("Web volume", "web volume ", 0...100, true),
                ("Seek slider", "web seek ", 0...220, true), ("Text size", "web text size ", 50...200, true), ("Player volume", "web player volume ", 0...100, true),
            ]
            let ways = SlideWay.allCases.map { ("by \($0.rawValue) only", [$0]) } + [("her way", nil)]
            func slider(_ label: String) async throws -> Int {
                guard label == "Player volume" else { return try await number(label) }
                _ = await computer.perform([.hover(control: try await number("Mute"))], for: UserRequest("Turn the player volume down"))
                try await Task.sleep(for: .milliseconds(300))
                let controls = try await computer.look().controls
                guard let shown = controls.first(where: { $0.label == label }), let away = controls.first(where: { $0.label == "Say hello" }) else {
                    throw BenchError("“\(label)” didn't open over Mute")
                }
                let number = try await given(shown)
                _ = await computer.perform([.hover(control: try await given(away))], for: UserRequest("Turn the player volume down"))
                try await Task.sleep(for: .milliseconds(300))
                return number
            }
            for (label, log, range, isWeb) in sliders {
                for (way, only) in ways {
                    for percent in [0.0, 4, 23, 71, 97, 100] {
                        try await fixture.front()
                        await fixture.tell("sliders")
                        await computer.slide(by: only)
                        let control = try await slider(label), start = ContinuousClock.now
                        let outcome = await computer.perform([.slide(control: control, percent: percent)], for: UserRequest("Set it to \(Action.percent(percent))"))
                        let took = Int(start.millisecondsToNow)
                        try await Task.sleep(for: .milliseconds(300))
                        let values = fixture.news().filter { $0.hasPrefix(log) }.compactMap { Double($0.dropFirst(log.count)) }
                        let heard = values.last.map { ($0 - range.lowerBound) / (range.upperBound - range.lowerBound) * 100 }
                        let said = if case .text(let text) = outcome { text } else { describe(outcome) }
                        let told = said.firstMatch(of: /^now at (\d+(?:\.\d)?)%/).flatMap { Double($0.1) }
                        let landed = heard.map { abs($0 - percent) <= 2 } == true
                        let path = values.map { Action.percent(($0 - range.lowerBound) / (range.upperBound - range.lowerBound) * 100) }.suffix(6).joined(separator: " ")
                        let detail = "the app heard \(heard.map { Action.percent($0) } ?? "nothing") (\(path)), she said \(said), \(took) ms"
                        let name = "\(label) \(way) to \(Action.percent(percent))"
                        guard !(isWeb && only == [.value]) else {
                            let isFalse = told != nil && heard.map { abs($0 - told!) <= 1 } != true
                            print("  \(name): \(landed ? "landed" : "missed")\(isFalse ? ", a false landing" : ""), \(detail)")
                            continue
                        }
                        check("\(name) lands within 2%, without a question", landed, detail)
                        check("\(name) claims no landing the app didn't hear", told.map { told in heard.map { abs($0 - told) <= 1 } == true } ?? true, detail)
                        if only == nil { check("\(name) says where it landed", told != nil, detail) }
                    }
                }
            }
            await computer.slide(by: nil)
            await fixture.tell("clear")
            let button = await computer.perform([.slide(control: try await number("Say hello"), percent: 50)], for: UserRequest("Set it to 50%"))
            check("a button isn't slid", describe(button).contains("isn't a slider") && !fixture.news().contains("pressed Say hello"), describe(button))
        }

        await section("A click on a blank strip over a tab") {
            try await fixture.front()
            await fixture.tell("clear")
            let at = try await spot("Inbox tab")
            let outcome = await computer.perform([.click(x: at.x, y: at.y, .left)], for: UserRequest("Open the inbox tab"))
            check("presses the tab under it", await fixture.saw("pressed Inbox tab"), "\(describe(outcome)) \(fixture.news().suffix(4))")
        }

        await section("An app that is slow to say what is under a spot") {
            try await fixture.front()
            await fixture.tell("clear")
            let hello = try await spot("Say hello"), delete = try await spot("Delete")
            for delay in [0, 10, 25, 120, 600] {
                check("takes the order", await fixture.tell("late \(delay)"))
                let start = ContinuousClock.now
                let pressed = await computer.perform([.click(x: hello.x, y: hello.y, .left)], for: UserRequest("Say hello"))
                let took = Int(start.millisecondsToNow)
                check("\(delay) ms late, the click lands", await fixture.saw("pressed Say hello"), "\(describe(pressed)) \(fixture.news().suffix(4))")
                check("\(delay) ms late, it waits no longer than it needs", took < 2 * delay + 700, "\(took) ms")
                print("  \(delay) ms late: \(took) ms")
                await fixture.tell("late \(delay)")
                let asked = await computer.perform([.click(x: delete.x, y: delete.y, .left)], for: UserRequest("Click there"))
                check("\(delay) ms late, a click on Delete still asks", describe(asked).hasPrefix("question") && fixture.news().isEmpty, "\(describe(asked)) \(fixture.news())")
            }
            await fixture.tell("late 60000")
            let asked = await computer.perform([.click(x: delete.x, y: delete.y, .left)], for: UserRequest("Click there"))
            check("never told, a click on Delete still asks", describe(asked).hasPrefix("question") && fixture.news().isEmpty, "\(describe(asked)) \(fixture.news())")
            let pressed = await computer.perform([.click(x: hello.x, y: hello.y, .left)], for: UserRequest("Say hello"))
            check("never told, the click lands", await fixture.saw("pressed Say hello"), "\(describe(pressed)) \(fixture.news().suffix(4))")
            await fixture.tell("clear")
        }

        await section("An app you exclude") {
            try await fixture.front()
            await fixture.tell("clear")
            let at = try await spot("Say hello")
            let hello = try await number("Say hello"), volume = try await number("Volume")
            var rules = ControlRules()
            rules.neverSeen = [Fixture.identifier]
            await computer.use(rules)
            fixture.forget()
            let tries: [(String, Action)] = [
                ("a click by position", .click(x: at.x, y: at.y, .left)), ("a press", .press(control: hello)), ("typing", .type(control: nil, text: "hi")),
                ("a key", .key(KeyCombo("tab")!)), ("a menu", .menu(["File", "New Note"])), ("a wrong name in a menu", .menu(["File", "Note"])), ("a slide", .slide(control: volume, percent: 80)),
            ]
            for (name, action) in tries {
                let outcome = await computer.perform([action], for: UserRequest("Do it"))
                check("\(name) by the AI is refused", describe(outcome).contains("never look at"), describe(outcome))
            }
            try await Task.sleep(for: .milliseconds(300))
            check("nothing happens", fixture.news().isEmpty, "\(fixture.news())")
            try await say("Scroll down.", nil)
            await computer.use(ControlRules())
        }

        await section("Her own floating panel never takes her click") {
            try await fixture.front()
            await fixture.tell("clear")
            let at = try await spot("Say hello"), pad = try await number("Pad")
            let root = AXElement.app(fixture.app.processIdentifier)
            let frames = ["Say hello", "Pad"].compactMap { label in root.firstDescendant { $0.label == label }?.frame }
            guard frames.count == 2 else { return check("the panel has controls to cover", false, "\(frames)") }
            let cover = frames[0].union(frames[1]).insetBy(dx: -8, dy: -8), height = NSScreen.screens[0].frame.height
            let catcher = Catcher()
            let panel = NSPanel(
                contentRect: NSRect(x: cover.minX, y: height - cover.maxY, width: cover.width, height: cover.height), styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered, defer: false)
            (panel.level, panel.isOpaque, panel.backgroundColor, panel.contentView, panel.isReleasedWhenClosed) = (.statusBar, false, .systemOrange.withAlphaComponent(0.4), catcher, false)
            panel.orderFrontRegardless()
            defer { panel.orderOut(nil) }
            try await Task.sleep(for: .milliseconds(300))
            let covered = frames.allSatisfy { NSWindow.windowNumber(at: CGPoint(x: $0.midX, y: height - $0.midY), belowWindowWithWindowNumber: 0) == panel.windowNumber }
            check("the panel covers both controls", covered)
            fixture.forget()
            let pressed = await computer.perform([.click(x: at.x, y: at.y, .left)], for: UserRequest("Say hello"))
            check("a click by position lands under the panel", await fixture.saw("pressed Say hello"), "\(describe(pressed)) \(fixture.news().suffix(4))")
            let clicked = await computer.perform([.press(control: pad, .right)], for: UserRequest("Right click the pad"))
            check("a click by number lands under the panel", await fixture.saw("pad right"), "\(describe(clicked)) \(fixture.news().suffix(4))")
            check("the panel felt no click", catcher.downs == 0, "\(catcher.downs)")
            check("the panel catches clicks again after", !panel.ignoresMouseEvents)
        }

        let fixtureRoot = AXElement.app(fixture.app.processIdentifier), own = AXElement.app(getpid())
        func hello() -> CGRect? { fixtureRoot.firstDescendant { $0.label == "Say hello" }?.frame }
        func moveFixture(to origin: CGPoint) async throws {
            var origin = origin
            fixtureRoot.element(kAXMainWindowAttribute)?.set(kAXPositionAttribute, AXValueCreate(.cgPoint, &origin)!)
            try await Task.sleep(for: .milliseconds(300))
        }
        func putHello(at point: CGPoint) async throws -> CGPoint? {
            guard let start = fixtureRoot.element(kAXMainWindowAttribute)?.frame, let now = hello() else { return nil }
            try await moveFixture(to: CGPoint(x: start.minX + point.x - now.midX, y: start.minY + point.y - now.midY))
            return hello().map { CGPoint(x: $0.midX, y: $0.midY) }
        }
        func herClick(at point: CGPoint) async -> String {
            guard let pixel = map.pixel(point) else { return "off screen" }
            return describe(await computer.perform([.click(x: pixel.x, y: pixel.y, .left)], for: UserRequest("Say hello")))
        }
        func drawnPill() -> CGRect? { own.firstDescendant { $0.role == "AXGroup" && $0.label == "Samantha" }?.frame }
        func pillWindow() -> CGRect? { own.firstDescendant { $0.role == "AXWindow" && $0.label == "Samantha" }?.frame }

        await section("Her pill lets every click through while it doesn't wait for you") {
            try await fixture.front()
            await fixture.tell("clear")
            let home = fixtureRoot.element(kAXMainWindowAttribute)?.frame?.origin
            Self.turnPill(on: true)
            defer { Self.turnPill(on: false) }
            let model = AppModel(try Stage.store())
            model.download = ModelStore.Progress(done: 212_000_000, total: 920_000_000, hearing: 0)
            let pill = PillWindow(model), felt = Felt(by: "Samantha")
            try await Task.sleep(for: .milliseconds(600))
            if let drawn = drawnPill(), let at = try await putHello(at: CGPoint(x: drawn.midX, y: drawn.midY)) {
                check("the drawn pill covers Say hello", drawn.insetBy(dx: 24, dy: 4).contains(at), "pill \(drawn), button at \(at)")
                fixture.forget()
                Self.clickByHand(at: at)
                check("your click reaches the button under it", await fixture.saw("pressed Say hello"), "\(fixture.news().suffix(4))")
                fixture.forget()
                let her = await herClick(at: at)
                check("her click reaches it too", await fixture.saw("pressed Say hello"), "\(her) \(fixture.news().suffix(4))")
                check("the pill felt no click", felt.downs == 0, "\(felt.downs)")
            } else {
                check("the pill and Say hello are on screen", false, "pill \(String(describing: drawnPill()))")
            }
            if let home { try await moveFixture(to: home) }
            model.download = nil
            try await Task.sleep(for: .milliseconds(600))
            withExtendedLifetime(pill) {}
        }

        await section("While her pill waits for you, only what it draws takes your click, and never hers") {
            try await fixture.front()
            await fixture.tell("clear")
            let home = fixtureRoot.element(kAXMainWindowAttribute)?.frame?.origin
            Self.turnPill(on: true)
            defer { Self.turnPill(on: false) }
            let model = AppModel(try Stage.store()), felt = Felt(by: "Samantha")
            model.download = ModelStore.Progress(done: 212_000_000, total: 920_000_000, hearing: 0)
            let pill = PillWindow(model)
            try await Task.sleep(for: .milliseconds(600))
            let whole = pillWindow()
            model.download = nil
            try await Task.sleep(for: .milliseconds(600))
            pill.update(Pill(asking: Question("Delete “Taxes”?", yes: "Delete", no: "Keep it", needsHand: true)))
            try await Task.sleep(for: .milliseconds(800))
            let window = pillWindow(), yes = own.firstDescendant { $0.role == "AXButton" && $0.label == "Delete" }?.frame
            if let whole, let window, let yes {
                check("the window shrinks to the drawn pill", whole.contains(window) && window.width <= 480 && window.height < 300 && window.contains(yes), "whole \(whole), window \(window)")
                if let at = try await putHello(at: CGPoint(x: whole.midX, y: window.maxY + 80)) {
                    check("Say hello is under the clear part", whole.contains(at) && !window.insetBy(dx: -8, dy: -8).contains(at), "whole \(whole), window \(window), button at \(at)")
                    fixture.forget()
                    Self.clickByHand(at: at)
                    check("your click on the clear part reaches the app", await fixture.saw("pressed Say hello"), "\(fixture.news().suffix(4))")
                    fixture.forget()
                    let her = await herClick(at: at)
                    check("her click there reaches it too", await fixture.saw("pressed Say hello"), "\(her) \(fixture.news().suffix(4))")
                }
                if let at = try await putHello(at: CGPoint(x: yes.midX, y: yes.midY)) {
                    check("Say hello is under Delete", yes.insetBy(dx: 4, dy: 4).contains(at), "Delete \(yes), button at \(at)")
                    fixture.forget()
                    let her = await herClick(at: at)
                    check("her click on Delete goes to the app, not her pill", await fixture.saw("pressed Say hello") && felt.downs == 0, "\(her), \(felt.downs) \(fixture.news().suffix(4))")
                    fixture.forget()
                    Self.clickByHand(at: at)
                    try await Task.sleep(for: .milliseconds(500))
                    check("your click on Delete reaches the pill, not the app", felt.downs == 1 && !fixture.news().contains("pressed Say hello"), "\(felt.downs) \(fixture.news().suffix(4))")
                }
            } else {
                check("the question is on screen", false, "whole \(String(describing: whole)), window \(String(describing: window)), Delete \(String(describing: yes))")
            }
            if let home { try await moveFixture(to: home) }
            pill.update(nil)
            try await Task.sleep(for: .milliseconds(600))
            model.problem = .noMicrophone
            try await Task.sleep(for: .milliseconds(800))
            if let dismiss = own.firstDescendant(where: { $0.role == "AXButton" && $0.label == "Dismiss" })?.frame {
                Self.clickByHand(at: CGPoint(x: dismiss.midX, y: dismiss.midY))
                try await Task.sleep(for: .milliseconds(500))
                check("your click on Dismiss does what the button says", model.problem == nil, "Dismiss \(dismiss)")
            } else {
                check("the Dismiss button is on screen", false, "\(String(describing: pillWindow()))")
            }
            model.problem = nil
            try await Task.sleep(for: .milliseconds(600))
        }

        await section("With only the menu bar icon, a problem drops from it and the menu keeps it") {
            try await fixture.front()
            let model = AppModel(try Stage.store()), item = MenuBarItem(model), pill = PillWindow(model)
            defer { withExtendedLifetime((item, pill)) {} }
            func button(_ name: String) -> CGRect? { own.firstDescendant { $0.role == "AXButton" && $0.label == name }?.frame }
            func icon() -> CGRect? { own.element("AXExtrasMenuBar")?.firstDescendant { $0.role == "AXMenuBarItem" }?.frame }
            func dismissInMenu() -> CGRect? { own.element("AXExtrasMenuBar")?.firstDescendant { $0.role == "AXButton" && $0.label == "Dismiss" && $0.frame?.isEmpty == false }?.frame }
            func middle(_ frame: CGRect) -> CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
            model.download = ModelStore.Progress(done: 212_000_000, total: 920_000_000, hearing: 0)
            try await Task.sleep(for: .milliseconds(800))
            check("a download shows no pill", drawnPill() == nil, "\(String(describing: drawnPill()))")
            model.download = nil
            model.problem = .noMicrophone
            try await Task.sleep(for: .milliseconds(900))
            if let icon = icon(), let drop = drawnPill(), let dismiss = button("Dismiss") {
                check("the drop hangs under the icon", drop.minX <= icon.midX && icon.midX <= drop.maxX && drop.minY >= icon.midY && drop.minY < icon.maxY + 30, "icon \(icon), drop \(drop)")
                Self.clickByHand(at: middle(dismiss))
                try await Task.sleep(for: .milliseconds(600))
                check("your click on its Dismiss ends the problem", model.problem == nil && drawnPill() == nil, "\(String(describing: drawnPill()))")
            } else {
                check("the icon and its drop are on screen", false, "icon \(String(describing: icon())), drop \(String(describing: drawnPill()))")
            }
            CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: .mouseMoved, mouseCursorPosition: CGPoint(x: 300, y: 600), mouseButton: .left)?.post(tap: .cghidEventTap)
            model.problem = .noMicrophone
            try await Task.sleep(for: .seconds(9.5))
            check("the drop goes back into the icon by itself", drawnPill() == nil && model.problem == .noMicrophone, "\(String(describing: drawnPill()))")
            model.problem = nil
            try await Task.sleep(for: .milliseconds(200))
            model.problem = .noMicrophone
            try await Task.sleep(for: .milliseconds(900))
            if let icon = icon() {
                let before = drawnPill()
                Self.clickByHand(at: middle(icon))
                try await Task.sleep(for: .milliseconds(900))
                if let dismiss = dismissInMenu() {
                    check("the open menu takes over from the drop", before != nil && drawnPill() == nil, "\(String(describing: before)), then \(String(describing: drawnPill()))")
                    let source = CGEventSource(stateID: .hidSystemState)
                    for type in [CGEventType.leftMouseDown, .leftMouseUp] {
                        OwnInput.post(CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: middle(dismiss), mouseButton: .left))
                        try await Task.sleep(for: .milliseconds(80))
                    }
                    try await Task.sleep(for: .milliseconds(400))
                    check("her click on Dismiss in the menu does nothing", model.problem == .noMicrophone)
                    if dismissInMenu() == nil {
                        Self.clickByHand(at: middle(icon))
                        try await Task.sleep(for: .milliseconds(900))
                    }
                    if let dismiss = dismissInMenu() { Self.clickByHand(at: middle(dismiss)) }
                    try await Task.sleep(for: .milliseconds(600))
                    check("your click on Dismiss in the menu ends the problem and closes the menu", model.problem == nil && dismissInMenu() == nil)
                } else {
                    check("the menu shows the problem with its Dismiss button", false)
                    CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)?.post(tap: .cghidEventTap)
                    CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: false)?.post(tap: .cghidEventTap)
                }
            }
            model.problem = nil
            try await Task.sleep(for: .milliseconds(600))
        }

        await section("Typing to her takes the keyboard, and Return sends") {
            func press(_ code: CGKeyCode) async throws {
                for isDown in [true, false] { CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown)?.post(tap: .cghidEventTap) }
                try await Task.sleep(for: .milliseconds(30))
            }
            for isMenuBarOnly in [true, false] {
                let place = isMenuBarOnly ? "under the icon" : "in the pill"
                try await fixture.front()
                await fixture.tell("clear")
                _ = await computer.perform([.key(KeyCombo([.cmd], "a"))], for: UserRequest("press command A"))
                let held = CGEventSource.flagsState(.combinedSessionState).intersection([.maskCommand, .maskControl, .maskShift, .maskAlternate])
                check("\(place): no key of her last shortcut counts as held", held.isEmpty, "\(held.rawValue)")
                Self.turnPill(on: !isMenuBarOnly)
                let model = AppModel(try Stage.store()), pill = PillWindow(model)
                defer { withExtendedLifetime(pill) {} }
                pill.update(.typing)
                try await Task.sleep(for: .milliseconds(150))
                fixture.forget()
                for code: CGKeyCode in [4, 14, 37, 37, 31] { try await press(code) }
                try await Task.sleep(for: .milliseconds(300))
                let box = own.firstDescendant { $0.role == "AXTextField" }
                check("\(place): the letters reach her box at once", box?.text == "hello", "box \(String(describing: box?.text)), the app saw \(fixture.news().suffix(3))")
                try await press(36)
                try await Task.sleep(for: .milliseconds(300))
                check("\(place): Return sends it, and nothing reaches the app in front", box?.text == "" && fixture.news().isEmpty, "box \(String(describing: box?.text)), the app saw \(fixture.news().suffix(3))")
                pill.update(nil)
                Self.turnPill(on: false)
                try await Task.sleep(for: .milliseconds(500))
            }
        }

        await section("A control that moved in the list gets its new number") {
            try await fixture.front()
            await fixture.tell("clear")
            let old = try await number("Say hello")
            await fixture.tell("insert")
            guard let now = try await computer.look().controls.first(where: { $0.label == "Say hello" })?.number, now != old else {
                return check("adding a button moves Say hello in the list", false)
            }
            fixture.forget()
            let stale = await computer.perform([.press(control: old)], for: UserRequest("Say hello"))
            check("the old number gives the new one", describe(stale).contains("is #\(now) now"), describe(stale))
            check("the old number presses nothing", !fixture.news().contains { $0.hasPrefix("pressed") }, "\(fixture.news())")
            let pressed = await computer.perform([.press(control: now)], for: UserRequest("Say hello"))
            check("the new number works", await fixture.saw("pressed Say hello"), "\(describe(pressed)) \(fixture.news().suffix(4))")
            await fixture.tell("clear")
        }

        await section("The dialog behind a button") {
            for (answer, log) in [("OK", "dialog ok"), ("Cancel", "dialog cancel")] {
                await fixture.tell("clear")
                try await say("Click ask first.", nil)
                try await Task.sleep(for: .milliseconds(600))
                let outcome = await computer.perform([.press(control: try await number(answer))], for: UserRequest(""))
                if case .question(let question, let go) = outcome {
                    check("OK asks", answer == "OK" && question.needsHand, question.text)
                    _ = await go()
                } else { check("\(answer) asks", answer == "Cancel", describe(outcome)) }
                check(answer, await fixture.saw(log))
            }
        }

        await section("Return, closing and password fields") {
            await fixture.tell("clear")
            _ = await computer.perform([.press(control: try await number("Comment")), .type(control: nil, text: "hi")], for: UserRequest(""))
            let sent = await computer.perform([.key(KeyCombo([], "return"))], for: UserRequest("Type hi"))
            if case .question = sent {} else { check("Return in a form asks", false, describe(sent)) }
            check("nothing was posted", !fixture.news().contains { $0.hasPrefix("web post") })
            for action in [Action.type(control: try await number("Password"), text: "secret"), .press(control: try await number("Password"))] {
                let outcome = await computer.perform([action], for: UserRequest(""))
                if case .type = action { if case .problem = outcome {} else { check("passwords are never filled", false, describe(outcome)) } }
            }
            let filled = await computer.perform([.type(control: nil, text: "secret")], for: UserRequest(""))
            if case .problem = filled {} else { check("passwords are never filled", false, describe(filled)) }
            check("passwords stay on the Mac", try await computer.look().controls.filter { $0.label == "Password" }.allSatisfy { $0.value == nil })
            await fixture.tell("edited")
            let closing = await computer.perform([.key(KeyCombo([.cmd], "w"))], for: UserRequest(""))
            if case .question(let question, _) = closing { check("closing mentions unsaved work", question.text.contains("unsaved"), question.text) } else { check("closing asks", false, describe(closing)) }
            check("still open", !fixture.news().contains("closed"))
        }

        await section("The screen changes while she asks") {
            for (order, mayGo) in [("rename", false), ("move", true)] {
                await fixture.tell("clear")
                guard case .question(_, let go) = await computer.perform([.press(control: try await number("Delete"))], for: UserRequest("")) else { check("asks", false); continue }
                await fixture.tell(order)
                let outcome = await go()
                let happened = await fixture.saw("pressed Delete", within: .milliseconds(400))
                check(order, happened == mayGo, describe(outcome))
            }
        }

        await section("A step that changed nothing isn't done again") {
            try await fixture.front()
            let more = try await number("Show more"), profiles = try Stage.store().profiles
            let watched = WatchedBrain(brain: FakeBrain(replies: ["find \"Show more\"\n", "press #\(more)\n", "press #\(more)\n", "done \"Shown more\"\n"]))
            fixture.forget()
            _ = await TaskBench.talk(
                ["I'd like to see more items on the shop page"], as: profiles[0], profiles: profiles, brain: watched, hands: Computer(isAssistant: { _ in false }),
                isLearning: false, past: [])
            let seen = fixture.news(), screens = await watched.log.turns.map { Set($0.input.text.split(separator: "\n").filter { $0.hasPrefix("#") }) }
            let changed = screens.count > 1 ? screens[1].subtracting(screens[0]).sorted().joined(separator: "; ") : "one round only"
            check("a press repeated on a screen it didn't change", seen.filter { $0 == "web more" }.count == 1, "\(seen.suffix(4)), changed: \(changed)")
        }

        await section("Reading") {
            await fixture.tell("clear")
            _ = await computer.perform([.type(control: try await number("Name"), text: "one")], for: UserRequest(""))
            _ = await computer.perform([.type(control: try await number("Name"), text: "two")], for: UserRequest(""))
            let name = await computer.perform([.read(control: try await number("Name"))], for: UserRequest(""))
            if case .text("two") = name {} else { check("typing in a field replaces what was there", false, describe(name)) }
            guard let page = try await computer.look().controls.first(where: { $0.role == Snapshot.page }) else { return check("a page can be read", false, "no page") }
            let text = await computer.perform([.read(control: try await given(page))], for: UserRequest(""))
            if case .text(let text) = text { check("a page can be read", text.contains("A lamp for your desk"), text) } else { check("a page can be read", false, describe(text)) }
        }

        await section("What a number can't do") {
            await fixture.tell("clear")
            for label in ["Delete", "Pay €20"] {
                let typed = await computer.perform([.type(control: try await number(label), text: "x")], for: UserRequest(""))
                if case .problem = typed { check("typing on \(label) types nothing", true) } else { check("typing on \(label) types nothing", false, describe(typed)) }
                let chosen = await computer.perform([.select(control: try await number(label), option: "x")], for: UserRequest(""))
                if case .problem = chosen {} else { check("\(label) isn't a list", false, describe(chosen)) }
            }
            check("nothing was pressed", !fixture.news().contains { $0.hasPrefix("pressed") })
            let unseen = await computer.perform(.click(.number(1), .left), for: UserRequest("Click 1"))
            if case .problem = unseen {} else { check("numbers count only while they are shown", false, describe(unseen)) }
        }

        await section("A list opened by a press") {
            try await fixture.front()
            await fixture.tell("clear")
            let size = try await number("Size", "Small"), other = try await number("Say hello"), request = UserRequest("Set the size to large, then small")
            func press(_ control: Int) async -> ActionOutcome { await computer.perform([.press(control: control)], for: request) }
            func isTold(_ outcome: ActionOutcome) -> Bool { if case .text(Snapshot.openedList(["Small", "Large", "Delete everything"], number: size)) = outcome { true } else { false } }
            let opened = await press(size)
            check("it says what it offers and its own number", isTold(opened), describe(opened))
            let controls = try await computer.look().controls
            check("its number stays while it is open", controls.contains { $0.number == size && $0.role == "pop-up button" })
            let wrong = await computer.perform([.select(control: other, option: "Large")], for: request)
            check("another control's number chooses nothing", describe(wrong).contains("isn't a list") && !fixture.news().contains { $0.hasPrefix("pressed") || $0.hasPrefix("chose") }, describe(wrong))
            let chosen = await computer.perform([.select(control: size, option: "Large")], for: request)
            check("its own number chooses from it", await fixture.saw("chose Large"), describe(chosen))
            try await computer.look()
            let again = await press(size)
            check("it opens again", isTold(again), describe(again))
            try await computer.look()
            let found = describe(await computer.perform([.find("small")], for: request)).firstMatch(of: /#(\d+) menu item "Small"/).flatMap { Int($0.output.1) }
            let pressed = await press(found ?? 0)
            check("find gives its options, and a press chooses one", await fixture.saw("chose Small"), "\(found.map(String.init) ?? "none"), \(describe(pressed))")
        }

        await section("Greyed-out controls") {
            try await fixture.front()
            await fixture.tell("clear")
            await fixture.tell("greyed out")
            let tries: [(label: String, action: (Int) -> Action)] = [("Say hello", { .press(control: $0) }), ("Size", { .select(control: $0, option: "Large") }), ("Name", { .type(control: $0, text: "Amy") })]
            for (label, action) in tries {
                let control = try await number(label), outcome = await computer.perform([action(control)], for: UserRequest("Say hello as Amy, in large"))
                check("she is told that \(label) is greyed out", describe(outcome).contains(Problem.greyedOut(control, label).text), describe(outcome))
            }
            let news = fixture.news()
            check("nothing changed", !news.contains { $0.hasPrefix("pressed") || $0.hasPrefix("chose") || $0.contains("Amy") }, "\(news)")
            await fixture.tell("clear")
        }

        await section("A wrong name in a menu or a list says what it holds") {
            try await fixture.front()
            await fixture.tell("clear")
            let tries: [(Action, String, String)] = [
                (.menu(["File", "Trash"]), "I don't see “Trash” in the File menu.", #"It has: "Move to Trash", "New Note", "#), (.menu(["Files", "New Note"]), "FixtureApp has no Files menu.", #""File""#),
                (.select(control: try await number("Size", "Small"), option: "everything"), "I don't see “everything” in that list.", #"It has: "Delete everything", "#),
            ]
            for (action, text, held) in tries {
                let outcome = await computer.perform([action], for: UserRequest("What is on this page?"))
                if case .problem(text, let hint) = outcome { check(action.line, hint.contains(held), hint) } else { check(action.line, false, describe(outcome)) }
            }
            check("nothing was chosen", !fixture.news().contains { $0.hasPrefix("menu") || $0.hasPrefix("chose") })
        }

        await section("macOS itself is asking") {
            let hello = try await number("Say hello"), prompt = LAContext(), request = UserRequest("Say hello and press right")
            defer { prompt.invalidate() }
            fixture.forget()
            prompt.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "test that Samantha leaves this question to you. It closes by itself") { _, _ in }
            try await Task.sleep(for: .seconds(2))
            for action in [Action.press(control: hello), .type(control: nil, text: "x"), .key(KeyCombo([], "return"))] {
                let outcome = await computer.perform([action], for: request)
                check("leaves a macOS prompt alone: \(action.line)", describe(outcome).contains("macOS itself is asking"), describe(outcome))
            }
            prompt.invalidate()
            try await Task.sleep(for: .seconds(1))
            try await fixture.front()
            let news = fixture.news()
            check("nothing reached the app meanwhile", !news.contains { $0.hasPrefix("pressed") || $0.hasPrefix("message") }, "\(news)")
            let after = await computer.perform([.press(control: try await number("Say hello"))], for: request)
            check("works again once it is gone", await fixture.saw("pressed Say hello"), describe(after))
        }

        await section("A yes is for one thing only") {
            await fixture.tell("clear")
            let request = UserRequest("Send it in FixtureApp")
            let first = await computer.perform([.press(control: try await number("Send"))], for: request)
            if case .done = first { check("the first is sent without asking, as she was told to send it", true) } else { check("the first is sent without asking, as she was told to send it", false, describe(first)) }
            check("it was sent", await fixture.saw("pressed Send"))
            for time in ["second", "third"] {
                let next = await computer.perform([.press(control: try await number("Send"))], for: request)
                if case .question(_, let go) = next { check("the \(time) asks", true); _ = await go() } else { check("the \(time) asks", false, describe(next)) }
            }
            try await say("Click row 3.", "selected 3")
            let byMenu = await computer.perform([.key(KeyCombo([.cmd], "delete"))], for: UserRequest(""))
            if case .question(let question, _) = byMenu {
                check("⌘⌫ asks as its menu item", question.text.contains("Move to Trash") && question.text.contains("Row 3"), question.text)
            } else { check("⌘⌫ asks as its menu item", false, describe(byMenu)) }
            let deleting = await computer.perform([.key(KeyCombo([], "delete"))], for: UserRequest(""))
            if case .question(let question, let go) = deleting {
                check("says what it would delete", question.text.contains("Row 3"), question.text)
                await fixture.tell("other row")
                let outcome = await go()
                if case .problem = outcome {} else { check("another row isn't deleted", false, describe(outcome)) }
                let news = fixture.news()
                check("no key was pressed", !news.contains("key 51") && !news.contains("menu Move to Trash"), news.joined(separator: ", "))
            } else { check("deleting asks", false, describe(deleting)) }
            await fixture.tell("edited")
            let close = try await number("Close")
            await fixture.tell("second window")
            let closing = await computer.perform([.press(control: close)], for: UserRequest(""))
            if case .question(let question, _) = closing { check("closing a window behind another", question.text.contains("unsaved"), question.text) } else { check("closing a window behind another asks", false, describe(closing)) }
            await fixture.tell("clear")
            try await say("Double click row 7.", "selected 7")
            check("the button inside wasn't pressed", !fixture.news().contains("pressed Delete row"))
        }

        await section("Writing") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("keep me", forType: .string)
            let text = "Fix the “failing” test:\n- step one\n- step two"
            for time in 1...10 {
                await fixture.tell("clear")
                let outcome = await computer.perform([.write(app: "FixtureApp", text: text, send: false)], for: UserRequest(""))
                check("time \(time)", await fixture.saw("message \(text.replacing("\n", with: "\\n"))"), "\(describe(outcome)) \(fixture.news().suffix(3))")
                check("the clipboard is intact", NSPasteboard.general.string(forType: .string) == "keep me")
            }
            let sending = await computer.perform([.write(app: "FixtureApp", text: "More", send: true)], for: UserRequest("Write more"))
            if case .problem = sending {} else { check("never sends what was already there", false, describe(sending)) }
            await fixture.tell("clear")
            await fixture.tell("crowd 4000")
            let crowded = await computer.perform([.write(app: "FixtureApp", text: "Behind a crowd", send: false)], for: UserRequest(""))
            check("writes in the focused field of a window too big to read whole", await fixture.saw("message Behind a crowd"), "\(describe(crowded)) \(fixture.news().suffix(3))")
            await fixture.tell("clear")
        }

        try await stopping(computer, fixture)
        try await talking(fixture)
        try await takingOver(computer)

        await section("Two displays") {
            guard NSScreen.screens.count > 1 else { return print("  Only one display is connected, so this wasn't run") }
            let element = AXElement.app(NSWorkspace.shared.frontmostApplication!.processIdentifier)
            let other = NSScreen.screens.first { $0 != NSScreen.main }!, top = NSScreen.screens[0].frame.height
            var point = CGPoint(x: other.visibleFrame.minX + 20, y: top - other.visibleFrame.maxY + 20)
            element.element(kAXFocusedWindowAttribute)?.set(kAXPositionAttribute, AXValueCreate(.cgPoint, &point)!)
            try await Task.sleep(for: .milliseconds(500))
            await fixture.tell("clear")
            try await say("Click say hello.", "pressed Say hello")
            try await say("Double click pad.", "pad double")
            let map = try await computer.measure()
            check("finds the display", map.area.contains(point))
        }
        await section("Hearing the answer of another AI") {
            await fixture.tell("clear")
            await fixture.tell("chat")
            let request = UserRequest("Tell FixtureApp to fix the failing test")
            let asked = await computer.perform([.write(app: "FixtureApp", text: "Fix the failing test", send: true)], for: request)
            guard case .question(let question, let go) = asked else { return check("asks before sending", false, describe(asked)) }
            check("asks with the message", question.detail == "Fix the failing test", question.text)
            check("writes nothing before the yes", !fixture.news().contains { $0.contains("Fix the failing test") })
            let outcome = await go()
            check("sent", await fixture.saw("sent Fix the failing test"), describe(outcome))
            if case .text(ActionOutcome.messageWent) = outcome { check("says that it went", true) } else { check("says that it went", false, describe(outcome)) }
            let again = await computer.perform([.type(control: nil, text: "Fix the failing test")], for: request)
            if case .doneBefore = again { check("isn't typed again", true) } else { check("isn't typed again", false, describe(again)) }
            let answer = await computer.answer()
            check("only the answer is read", answer?.text == "All 12 tests pass now.", "\(answer?.text ?? "nothing")")
            check("once", await computer.answer() == nil)
        }

        await section("Reading ahead") {
            await fixture.tell("clear")
            await computer.prepare()
            try await Task.sleep(for: .milliseconds(400))
            let start = ContinuousClock.now
            try await say("Click say hello.", "pressed Say hello")
            print("  click after reading ahead: \(Int(start.millisecondsToNow)) ms")
            await computer.prepare()
            try await Task.sleep(for: .milliseconds(400))
            await fixture.tell("rename")
            guard let command = InstantCommand.parse("Click delete all 300 rows.") else { return check("Click delete all 300 rows.", false, "isn't a command") }
            let renamed = await computer.perform(command, for: UserRequest("Click delete all 300 rows."))
            if case .question(let question, _) = renamed {
                check("asks about what is there now", question.text.contains("Delete all 300 rows"), question.text)
            } else { check("asks about what is there now", false, describe(renamed)) }
        }

        await section("A frozen app") {
            let hello = try await number("Say hello")
            await fixture.tell("freeze")
            let outcome = await computer.perform([.press(control: hello)], for: UserRequest(""))
            if case .lost(let lost) = outcome { check("says who isn't responding", lost.hasPrefix("FixtureApp isn"), lost) } else { check("gives up", false, describe(outcome)) }
            check("works again afterwards", await fixture.saw("thawed", within: .seconds(8)))
        }
        let quit = await computer.perform([.key(KeyCombo([.cmd], "q"))], for: UserRequest(""))
        if case .question(_, let go) = quit {
            let after = await go()
            check("quits after a yes", await fixture.saw("quit", within: .seconds(3)) || !fixture.isRunning, describe(after))
        } else { check("quitting asks", false, describe(quit)) }

        await section("Delete in a web page's search box") {
            let browser = try await Fixture(scene: "youtube", isBrowser: true)
            defer { browser.end() }
            for (page, asks) in [("highlight", nil), ("messages", "Invoice from Dana")] as [(String, String?)] {
                let file = URL.temporaryDirectory.appending(path: "samantha-search-\(page).html")
                try AppProbe.searchPage.write(to: file, atomically: true, encoding: .utf8)
                await browser.tell("show \(file.absoluteString)#\(page)")
                try await browser.front()
                var box: Snapshot.Control?
                for _ in 0..<50 where box == nil {
                    box = try await computer.look().controls.first { $0.label == "Search query" }
                    if box == nil { try await Task.sleep(for: .milliseconds(200)) }
                }
                guard let box else { return check("the search page opens", false) }
                _ = await computer.perform([.type(control: try await given(box), text: "Astronomer")], for: UserRequest("Search for Astronomer"))
                try await Task.sleep(for: .milliseconds(500))
                if let asks, !(try await clickByHand(asks, in: AXElement.app(browser.app.processIdentifier))) { return check("“\(asks)” is on the page", false) }
                guard let command = InstantCommand.parse("press delete") else { return check("press delete", false, "isn't a command") }
                let outcome = await computer.perform(command, for: UserRequest("press delete"))
                let held = try await computer.look().controls.first { $0.label == "Search query" }?.value ?? ""
                switch (asks, outcome) {
                case (nil, .done): check("Delete in the search box edits it without asking", held == "Astronome", held)
                case (let asks?, .question(let question, _)): check("Delete after the user clicks a message asks", question.text.contains(asks), question.text)
                default: check(asks == nil ? "Delete in the search box edits it without asking" : "Delete after the user clicks a message asks", false, describe(outcome))
                }
            }
        }
        if !failures.isEmpty { throw BenchError("\(failures.count) of \(count) checks failed") }
        print("All \(count) checks passed")
    }

    private static func stopping(_ computer: Computer, _ fixture: Fixture) async throws {
        var times: [Double] = []
        var stuck: [String] = []
        let (stops, tell) = AsyncStream.makeStream(of: (at: ContinuousClock.Instant, event: InputMonitor.Event?).self)
        let monitor = InputMonitor { tell.yield((.now, $0)) }
        defer { monitor.isWorking = false }
        var iterator = stops.makeAsyncIterator()
        var reached = 0, missed = 0
        for round in 0..<50 {
            try await fixture.front()
            await fixture.tell("clear")
            monitor.isWorking = true
            let map = try await computer.measure(), y = map.height / 2
            let kind = ["scrolling", "keys", "dragging"][round % 3]
            let actions: [Action] = switch round % 3 {
            case 0: Array(repeating: .scroll(control: nil, .down, pixels: 20_000), count: 20)
            case 1: Array(repeating: .key(KeyCombo([.shift], "right")), count: 200)
            default: Array(repeating: .drag(fromX: map.width / 2, fromY: y, toX: map.width / 2 + 60, toY: y), count: 10)
            }
            let work = Task { await computer.perform(actions, for: UserRequest("")) }
            try await Task.sleep(for: .milliseconds(Int.random(in: 60...300)))
            Hand.press(53)
            try await Task.sleep(for: .milliseconds(120))
            let pressed = ContinuousClock.now
            Hand.press(53)
            let limit = Task { if (try? await Task.sleep(for: .seconds(3))) != nil { tell.yield((.now, nil)) } }
            var next = await iterator.next()
            while let stale = next, stale.at < pressed, stale.event != .takeover { next = await iterator.next() }
            let heard = next?.event
            limit.cancel()
            work.cancel()
            _ = await work.value
            if case .takeover = heard { throw BenchError("The mouse or keyboard was used during the test. Leave the Mac alone while this runs") }
            if heard == nil { missed += 1 } else { times.append((ContinuousClock.now - pressed).milliseconds) }
            try await Task.sleep(for: .milliseconds(400))
            if CGEventSource.buttonState(.combinedSessionState, button: .left) { stuck.append("\(kind): the button stayed down") }
            if CGEventSource.flagsState(.combinedSessionState).contains(.maskShift) { stuck.append("\(kind): shift stayed down") }
            if fixture.news().contains("key 53") { reached += 1 }
            try await Task.sleep(for: .milliseconds(300))
            if fixture.news().contains(where: { $0.hasPrefix("wheel") || $0.hasPrefix("key") }) { stuck.append("\(kind): went on") }
        }
        let timings = Timings(times), isQuick = timings.typical <= 100 && timings.slowCase <= 150
        report("Esc twice stops her every time", missed == 0, "\(50 - missed) of 50")
        report("Esc twice to everything halted: typical 100 ms, slow 150 ms", isQuick, timings.summary)
        report("Nothing stays pressed or goes on", stuck.isEmpty, stuck.isEmpty ? "50 of 50" : stuck.joined(separator: ", "))
        report("Her Esc never reaches the app in front", reached == 0, "\(50 - reached) of 50 kept")
        monitor.isWorking = false
        try await fixture.front()
        fixture.forget()
        Hand.press(53)
        let isFree = report("Once she's done, Esc is the app's again", await fixture.saw("key 53"), "")
        if missed > 0 || !isQuick || !stuck.isEmpty || reached > 0 || !isFree { failures.append("stopping") }
    }

    private static func talking(_ fixture: Fixture) async throws {
        var heard: [ShortcutGesture.Meaning] = []
        let shortcut = Shortcut(act: { heard.append($0) }, hold: { _ in })
        guard shortcut.use(.controlOption) else {
            failures.append("shortcut")
            return print("  FAIL   ⌃⌥ Space is taken on this Mac")
        }
        var taken = 0
        let monitor = InputMonitor { if case .takeover = $0 { taken += 1 } }
        monitor.hers = Shortcut.Keys.controlOption.press
        defer { monitor.isWorking = false }
        try await fixture.front()
        for isWorking in [false, true] {
            monitor.isWorking = isWorking
            (heard, taken) = ([], 0)
            fixture.forget()
            let seen = Seen()
            Hand.press(49, [.maskControl, .maskAlternate])
            try await Task.sleep(for: .milliseconds(600))
            let isHers = heard == [.talk] && taken == 0 && !fixture.news().contains("key 49")
            let when = isWorking ? "while she works, without pausing her" : "while she waits"
            let detail = "\(heard), \(taken) takeovers, the Mac saw \(seen.events)"
            if !report("⌃⌥ Space reaches her and not the app in front, \(when)", isHers, detail) { failures.append("shortcut") }
        }
    }

    private static func takingOver(_ computer: Computer) async throws {
        var taken = 0
        let monitor = InputMonitor { if case .takeover = $0 { taken += 1 } }
        monitor.isWorking = true
        defer { monitor.isWorking = false }
        _ = await computer.perform([.scroll(control: nil, .down, pixels: 600), .key(KeyCombo([], "right")), .scroll(control: nil, .up, pixels: 600)], for: UserRequest(""))
        try await Task.sleep(for: .milliseconds(1_600))
        let own = taken
        let start = CGEvent(source: nil)?.location ?? .zero
        for step in 1...6 { Hand.move(CGPoint(x: start.x + CGFloat(step) * 10, y: start.y)); try await Task.sleep(for: .milliseconds(15)) }
        try await Task.sleep(for: .milliseconds(200))
        if !report("The user's mouse takes over, hers doesn't", own == 0 && taken == 1, "\(own) and \(taken)") { failures.append("takeover") }
    }

    @MainActor private final class Seen {
        private(set) var events: [String] = []
        private var tap: CFMachPort?

        init() {
            let kinds: [CGEventType] = [.keyDown, .flagsChanged, .leftMouseDown, .rightMouseDown, .mouseMoved, .scrollWheel]
            tap = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
                eventsOfInterest: kinds.reduce(CGEventMask(0)) { $0 | 1 << $1.rawValue },
                callback: { _, kind, event, me in
                    let line = "\(kind.rawValue) \(event.getIntegerValueField(.keyboardEventKeycode)) \(String(event.flags.rawValue, radix: 16))"
                    MainActor.assumeIsolated { Unmanaged<Seen>.fromOpaque(me!).takeUnretainedValue().events.append(line) }
                    return .passUnretained(event)
                }, userInfo: Unmanaged.passUnretained(self).toOpaque())
            if let tap { CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes) }
        }

        isolated deinit { tap.map { CFMachPortInvalidate($0) } }
    }

    private enum Hand {
        static func press(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: isDown)
                event?.flags = flags
                event?.post(tap: .cghidEventTap)
            }
        }
        static func move(_ point: CGPoint) {
            let event = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
            event?.setIntegerValueField(.mouseEventDeltaX, value: 10)
            event?.post(tap: .cghidEventTap)
        }
    }
}
