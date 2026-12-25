import AppKit
import Carbon.HIToolbox
import CoreGraphics
import Foundation
import SamanthaTesting
import Synchronization
import Testing

@testable import SamanthaControl
@testable import SamanthaCore

private final class ReadAloud: NSView {
    nonisolated(unsafe) static var onMain: [Bool] = []
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? {
        Self.onMain.append(Thread.isMainThread)
        return .group
    }
}

private final class Heard: NSObject {
    nonisolated(unsafe) var values: [Double] = []
    @MainActor @objc func slid(_ slider: NSSlider) { values.append(slider.doubleValue) }
}

private final class Stand {
    let frame: CGRect, inset: Double, heeds: Set<SlideWay>, creep: Double, step: Double
    var value: Double?, moves: [(way: SlideWay, aim: Double)] = [], vanishes = false, stopsAfter: Int?

    init(at value: Double?, inset: Double = 0, heeds: Set<SlideWay>, creep: Double = 0, step: Double = 0, frame: CGRect = CGRect(x: 0, y: 0, width: 200, height: 10)) {
        (self.value, self.inset, self.heeds, self.creep, self.step, self.frame) = (value, inset, heeds, creep, step, frame)
    }

    func read() -> Slider? {
        guard !vanishes || moves.isEmpty else { return nil }
        value = value.map { min($0 + creep, 100) }
        return Slider(frame: frame, value: value, range: value.map { _ in 0...100 })
    }

    func move(_ way: SlideWay, to aim: Double) -> Bool {
        moves.append((way, aim))
        if moves.count == stopsAfter { withUnsafeCurrentTask { $0?.cancel() } }
        guard heeds.contains(way) else { return way != .value }
        let raw = way == .value ? aim * 100 : min(max((aim - inset) / (1 - 2 * inset), 0), 1) * 100
        value = step > 0 ? (raw / step).rounded() * step : raw
        return true
    }

    func slide(to wanted: Double, by ways: [SlideWay] = SlideWay.allCases) async throws -> Slider.Landing {
        if stopsAfter == 0 { withUnsafeCurrentTask { $0?.cancel() } }
        return try await Slider.slide(to: wanted, by: ways, read: read, move: move, pause: { _ in try Task.checkCancellation() })
    }
}

extension Slider.Landing {
    fileprivate var share: Double? { if case .moved(let slider) = self { slider.share } else { nil } }
    fileprivate func isAt(_ wanted: Double) -> Bool { if case .moved(let slider) = self { slider.isAt(wanted) } else { false } }
}

@Test func thePermissionIsNamedAsThisMacOSNamesIt() {
    func system(_ major: Int, _ minor: Int) -> OperatingSystemVersion { OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 1) }
    func name(_ major: Int, _ minor: Int) -> String { AccessibilityAccess.name(on: system(major, minor)) }
    #expect([name(15, 7), name(26, 5)] == ["Accessibility", "Accessibility"])
    #expect([name(27, 0), name(27, 2)] == ["Device Control and Data Access", "Device Control and Data Access"])
    #expect([name(27, 3), name(27, 4), name(28, 0)] == Array(repeating: "System & App Protection Override", count: 3))
    #expect([system(27, 3), system(28, 0)].allSatisfy(AccessibilityAccess.isOnlyInSettings) && ![system(14, 8), system(26, 5), system(27, 2)].contains(where: AccessibilityAccess.isOnlyInSettings))
}

@Suite struct KeyboardTests {
    @Test func onlyStepsThatEditTextGoToTheBoxBehindAHighlightedSuggestion() {
        let edits: [Action] = [.key(KeyCombo([], "delete")), .key(KeyCombo([], "forwarddelete")), .key(KeyCombo([], "space")), .key(KeyCombo([], "a")),
            .key(KeyCombo([.cmd], "delete")), .type(control: nil, text: "jazz"), .paste]
        let others: [Action] = [.key(KeyCombo([], "return")), .key(KeyCombo([], "enter")), .key(KeyCombo([], "down")), .key(KeyCombo([], "tab")),
            .key(KeyCombo([], "escape")), .type(control: 3, text: "jazz"), .copy, .press(control: 2), .click(x: 10, y: 10, .left)]
        #expect(edits.allSatisfy(Computer.editsText))
        #expect(!others.contains(where: Computer.editsText))
    }
}

@Suite struct MenuKeyTests {
    @Test(arguments: [
        ("cmd+delete", nil, 23, nil, 0, true), ("delete", nil, 23, nil, 0, false), ("cmd+opt+delete", nil, 23, nil, 0, false),
        ("cmd+opt+delete", nil, 23, nil, 2, true), ("cmd+shift+delete", nil, 23, nil, 1, true), ("cmd+opt+shift+delete", nil, 23, nil, 3, true),
        ("cmd+ctrl+delete", nil, 23, nil, 4, true), ("delete", nil, 23, nil, 8, true), ("ctrl+delete", nil, 23, nil, 12, true), ("delete", nil, nil, "\u{7F}", 8, true),
        ("cmd+delete", nil, nil, "\u{8}", nil, true), ("cmd+delete", 51, nil, nil, 0, true), ("forwarddelete", 117, nil, nil, 8, true), ("forwarddelete", nil, 10, nil, 8, true),
        ("forwarddelete", nil, 23, nil, 8, false), ("cmd+delete", 0, 0, "D", 0, false), ("cmd+d", nil, nil, "D", 0, false),
    ] as [(String, Int?, Int?, String?, Int?, Bool)])
    func aMenuItemTakesOnlyItsOwnKeys(_ keys: String, _ code: Int?, _ glyph: Int?, _ character: String?, _ modifiers: Int?, _ takes: Bool) {
        #expect(Computer.takes(KeyCombo(keys)!, code: code, glyph: glyph, character: character, modifiers: modifiers) == takes)
    }
}

@Suite struct ControlTests {
    @Test func aMenuItemThatTakesNoPressIsAProblem() {
        #expect(throws: Problem.self, "macOS as a whole can't be pressed") { try Computer.pressed(AXElement(AXUIElementCreateSystemWide())) }
    }

    @MainActor @Test func aWrongNameInAMenuSaysWhichItemsCanBeUsed() async throws {
        OwnWindow.launch()
        let bar = NSMenu(), file = NSMenu(title: "File"), before = NSApp.mainMenu
        file.autoenablesItems = false
        for title in ["Save", "Export as PDF…", "Export…"] { file.addItem(withTitle: title, action: nil, keyEquivalent: "") }
        file.insertItem(.separator(), at: 1)
        file.item(withTitle: "Export…")?.isEnabled = false
        bar.addItem(withTitle: "Notes", action: nil, keyEquivalent: "").submenu = NSMenu()
        bar.addItem(withTitle: "File", action: nil, keyEquivalent: "").submenu = file
        NSApp.mainMenu = bar
        defer { NSApp.mainMenu = before }
        try await Task.detached {
            let top = try #require(AXElement.app(getpid()).element(kAXMenuBarAttribute)).children
            let menu = try #require(top.first { $0.label == "File" }?.children.first).children
            func pick(_ name: String) throws -> String { try Computer.pick(name, from: menu) { .notInMenu(name, below: "File", of: "Notes", holding: $0) }.title }
            #expect(menu.count == 4)
            #expect(try pick("export as pdf") == "Export as PDF…" && pick("Export…") == "Export…")
            #expect(throws: Problem("I don't see “Export as” in the File menu.", hint: #"It has: "Export as PDF…", "Save"."#)) { try pick("Export as") }
        }.value
    }

    @Test func waitsForAnAnswerOnlyAsLongAsItNeeds() async throws {
        func settle(_ answers: [String?], _ needed: @escaping (String) -> Int = { _ in 4 }, within limit: Duration = .seconds(86_400)) async throws -> (answer: String?, asked: Int) {
            var asked = 0
            let answer = try await AXElement.settled(within: limit, every: .milliseconds(1), ask: { defer { asked += 1 }; return answers[min(asked, answers.count - 1)] }, needed: needed)
            return (answer, asked)
        }
        let patient: (String) -> Int = { ["page": 100, "group": 16][$0] ?? 4 }
        #expect(try await settle(["Play"]) == ("Play", 4))
        #expect(try await settle(["page", "page", "Play"], patient) == ("Play", 6))
        #expect(try await settle(Array(repeating: "page", count: 90) + ["Play"], patient) == ("Play", 94), "It keeps asking while the answer is doubtful")
        #expect(try await settle(["group"], patient) == ("group", 16), "A group that stays is what is there")
        #expect(try await settle(["page"], patient) == ("page", 100), "A doubtful answer that stays is what is there")
        #expect(try await settle(["Play"], within: .zero) == ("Play", 4), "A busy Mac runs out of time, not of right answers")
        #expect(try await settle((0..<9_000).map { "\($0)" }, within: .milliseconds(40)).answer == nil, "An answer that never stays")
    }

    @MainActor @Test func herOwnWindowsAreReadOnTheMainThread() async {
        let window = OwnWindow.open(ReadAloud(frame: CGRect(x: 0, y: 0, width: 40, height: 40)))
        defer { window.orderOut(nil) }
        await Task.detached { _ = AXElement.app(getpid()).descendants().map(\.role) }.value
        #expect(!ReadAloud.onMain.isEmpty && ReadAloud.onMain.allSatisfy(\.self))
    }

    @MainActor @Test func theFocusedFieldIsReadWhenAWindowIsTooBigToReadWhole() async {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        for step in 0..<30 {
            let button = NSButton(title: "Step \(step)", target: nil, action: nil)
            button.frame = CGRect(x: 0, y: step * 10, width: 100, height: 10)
            view.addSubview(button)
        }
        let box = NSScrollView(frame: CGRect(x: 120, y: 20, width: 160, height: 80)), input = NSTextView(frame: CGRect(x: 0, y: 0, width: 160, height: 80))
        input.setAccessibilityLabel("Message input")
        box.documentView = input
        view.addSubview(box)
        let window = OwnWindow.open(view)
        defer { window.orderOut(nil) }
        let misses = await Task.detached { () -> [String] in
            let app = AXElement.app(getpid())
            guard let field = app.firstDescendant(where: { $0.role == kAXTextAreaRole && $0.label == "Message input" }),
                let place = field.element(kAXWindowAttribute)
            else { return ["no input"] }
            let cut = Reading.window(place, focus: field, limit: 10), tree = cut.tree
            var misses = cut.isWhole ? ["the reading wasn't cut"] : []
            guard let focused = tree.focused else { return misses + ["the focused input is missing"] }
            if cut.index(of: field) != focused || tree.messageField() != focused { misses.append("the input isn't where to write") }
            if !tree.ancestors(focused).contains(0) { misses.append("the input lost its window") }
            if tree.snapshot(app: "Test", window: "", area: .infinite).snapshot.focused == nil { misses.append("the input isn't listed") }
            if Reading.window(place, focus: app, limit: 10).tree.focused != nil { misses.append("a focus outside the window was read") }
            return misses
        }.value
        #expect(misses.isEmpty, "\(misses)")
    }

    @MainActor @Test func aFoundNumberLastsUntilTheWindowReallyChanges() async {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        for step in 0..<8 {
            let button = NSButton(title: "Kept \(step)", target: nil, action: nil)
            button.frame = CGRect(x: 0, y: step * 30, width: 100, height: 24)
            view.addSubview(button)
        }
        let window = OwnWindow.open(view)
        defer { window.orderOut(nil) }
        let app = App(pid: getpid(), name: "Test", bundle: "", isBrowser: false, engine: nil)
        func read() async -> Computer.Shown? {
            await Task.detached {
                guard let place = AXElement.app(getpid()).firstDescendant(where: { $0.role == kAXButtonRole && $0.label.hasPrefix("Kept ") })?.element(kAXWindowAttribute)
                else { return nil }
                let reading = Reading.window(place, focus: nil)
                return Computer.Shown(app: app, reading: reading, order: Array(reading.tree.snapshot(app: "Test", window: "", area: .infinite).order.prefix(4)))
            }.value
        }
        guard var first = await read(), let second = await read() else { return #expect(Bool(false), "The window wasn't read") }
        let beyond = first.reading.tree.snapshot(app: "Test", window: "", area: .infinite).order[6], found = [first.reading.elements[beyond]]
        first.order.append(beyond)
        guard let kept = Computer.keeping(found, from: first, in: second) else { return #expect(Bool(false), "The found number was dropped") }
        #expect(kept.order.count == 5 && kept.reading.elements[kept.order[4]] == found[0], "Number 5 is still the button find gave it")
        let listed = kept.reading.tree.label(kept.order[0])
        view.subviews.first { ($0 as? NSButton)?.title == listed }?.removeFromSuperview()
        guard var third = await read() else { return #expect(Bool(false), "The window wasn't read") }
        #expect(Computer.keeping(found, from: kept, in: third) == nil, "The listed buttons changed")
        let other = third.reading.tree.snapshot(app: "Test", window: "", area: .infinite).order[5], gone = third.reading.tree.label(other)
        third.order.append(other)
        view.subviews.first { ($0 as? NSButton)?.title == gone }?.removeFromSuperview()
        if let fourth = await read() { #expect(Computer.keeping([third.reading.elements[other]], from: third, in: fourth) == nil, "The found button is gone") }
    }

    @MainActor @Test func aFoundNumberLastsWhenTheCursorMovesIntoAFoundBox() async {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        for step in 0..<6 {
            let button = NSButton(title: "Focus \(step)", target: nil, action: nil)
            button.frame = CGRect(x: 0, y: step * 30, width: 100, height: 24)
            view.addSubview(button)
        }
        let input = NSTextField(frame: CGRect(x: 120, y: 0, width: 150, height: 24))
        input.setAccessibilityLabel("Focus box")
        view.addSubview(input)
        let window = OwnWindow.open(view)
        defer { window.orderOut(nil) }
        let app = App(pid: getpid(), name: "Test", bundle: "", isBrowser: false, engine: nil)
        func read(focused: Bool) async -> Reading? {
            await Task.detached {
                let root = AXElement.app(getpid())
                guard let box = root.firstDescendant(where: { $0.role == kAXTextFieldRole && $0.label == "Focus box" }), let place = box.element(kAXWindowAttribute) else { return nil }
                return Reading.window(place, focus: focused ? box : nil)
            }.value
        }
        guard let before = await read(focused: false), let after = await read(focused: true), let box = before.tree.nodes.indices.first(where: { before.tree.label($0) == "Focus box" })
        else { return #expect(Bool(false), "The window wasn't read") }
        let buttons = before.tree.nodes.indices.filter { before.tree.label($0).hasPrefix("Focus ") && $0 != box }
        let found = [before.elements[box], before.elements[buttons[5]]]
        let first = Computer.Shown(app: app, reading: before, order: Array(buttons.prefix(4)) + [box, buttons[5]])
        let swapped = Array(buttons.prefix(3)).compactMap { after.index(of: before.elements[$0]) } + [after.index(of: found[0])!]
        guard let kept = Computer.keeping(found, from: first, in: Computer.Shown(app: app, reading: after, order: swapped)) else {
            return #expect(Bool(false), "The cursor moving into a found box dropped the found numbers")
        }
        #expect(kept.order.count == 6 && kept.order.suffix(2).map { kept.reading.elements[$0] } == found, "Numbers 5 and 6 are still what find gave")
        let moved = Array(buttons.prefix(4).dropFirst()).compactMap { after.index(of: before.elements[$0]) } + [after.index(of: before.elements[buttons[4]])!]
        #expect(Computer.keeping(found, from: first, in: Computer.Shown(app: app, reading: after, order: moved)) == nil, "Another button moved into the numbers")
    }

    @MainActor @Test func aMessageBoxThatEmptiesIsSeenAsSent() async {
        let box = NSScrollView(frame: CGRect(x: 20, y: 20, width: 260, height: 80)), input = NSTextView(frame: CGRect(x: 0, y: 0, width: 260, height: 80))
        input.setAccessibilityLabel("Message to the team")
        input.string = "See you at 8"
        box.documentView = input
        let window = OwnWindow.open(box)
        defer { window.orderOut(nil) }
        guard let field = await Task.detached(operation: { AXElement.app(getpid()).firstDescendant { $0.role == kAXTextAreaRole && $0.label == "Message to the team" } }).value
        else { return #expect(Bool(false), "No box") }
        let node = Reading.node(field)
        let sending = Task.detached { await Computer.empties(field, node, within: .seconds(86_400)) }
        try? await Task.sleep(for: .milliseconds(150))
        input.string = ""
        #expect(await sending.value, "The box emptied")
        input.string = "Still here"
        #expect(await Task.detached { await Computer.empties(field, node, within: .milliseconds(300)) }.value == false, "The text stayed")
    }

    @MainActor @Test func herFloatingPanelsLetHerOwnClicksThroughAndThenCatchClicksAgain() async {
        OwnWindow.launch()
        let frame = CGRect(x: -20_000, y: -20_000, width: 300, height: 200)
        func window(_ level: NSWindow.Level, ignoring: Bool = false) -> NSWindow {
            let window = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            (window.level, window.ignoresMouseEvents, window.isReleasedWhenClosed, window.animationBehavior) = (level, ignoring, false, .none)
            window.orderFrontRegardless()
            return window
        }
        let pill = window(.statusBar), marks = window(.statusBar, ignoring: true), settings = window(.normal)
        defer { [pill, marks, settings].forEach { $0.orderOut(nil) } }
        let opened = await Desktop.letHerClicksThrough()
        #expect(opened.contains(pill) && !opened.contains(marks) && !opened.contains(settings))
        #expect(pill.ignoresMouseEvents && marks.ignoresMouseEvents && !settings.ignoresMouseEvents)
        await Desktop.catchClicksAgain(opened)
        #expect(!pill.ignoresMouseEvents && marks.ignoresMouseEvents && !settings.ignoresMouseEvents, "Each panel is as it was")
    }

    @Test func textThatWentWithAnEmptiedBoxIsNotTypedIntoItAgain() {
        let box = AXElement.app(getpid()), other = AXElement.app(1), request = UUID()
        let went = Computer.Typing(request: request, box: box, text: "Swing at 58 percent")
        #expect(Computer.typesAgain(.type(control: 3, text: "Swing at 58 percent"), into: box, after: went, in: request))
        #expect(Computer.typesAgain(.type(control: nil, text: "swing at 58 percent "), into: box, after: went, in: request))
        #expect(!Computer.typesAgain(.type(control: 3, text: "Swing at 60 percent"), into: box, after: went, in: request))
        #expect(!Computer.typesAgain(.type(control: 3, text: "Swing at 58 percent"), into: other, after: went, in: request))
        #expect(!Computer.typesAgain(.type(control: 3, text: "Swing at 58 percent"), into: box, after: went, in: UUID()), "A new request may type it again")
        #expect(!Computer.typesAgain(.press(control: 3), into: box, after: went, in: request))
        #expect(Computer.typesAgain(.write(app: "Any", text: "Swing at 58 percent", send: true), into: box, after: went, in: request))
        #expect(!Computer.typesAgain(.write(app: "Any", text: "Swing at 60 percent", send: true), into: box, after: went, in: request))
        #expect(!Computer.typesAgain(.type(control: 3, text: "Swing at 58 percent"), into: box, after: nil, in: request))
    }

    @Test func textThatOnlyShowedLateIsNotTypedAgain() {
        let box = AXElement.app(getpid()), other = AXElement.app(1), request = UUID(), text = "See you at six ❤️"
        let unseen = Computer.Typing(request: request, box: box, text: text, before: "Hi Lena. ")
        func shows(_ now: String?, _ action: Action = .type(control: nil, text: "See you at six ❤️"), into target: AXElement? = nil, in id: UUID? = nil) -> Bool {
            Computer.showsLate(action, into: target ?? box, after: unseen, in: id ?? request) { _ in now }
        }
        #expect(shows("Hi Lena. See you at six"), "It came after she stopped waiting")
        #expect(shows("Hi Lena. See you at six", .type(control: 4, text: "See you at six")))
        #expect(!shows("Hi Lena. "), "It never came, so she may type it")
        #expect(!shows(nil))
        #expect(!shows("Hi Lena. See you at six", .type(control: nil, text: "See you at seven")))
        #expect(!shows("Hi Lena. See you at six", into: other))
        #expect(!shows("Hi Lena. See you at six", in: UUID()), "A new request may type it again")
        #expect(!Computer.showsLate(.type(control: nil, text: text), into: box, after: nil, in: request) { _ in text })
    }

    @Test func textInsideABoxCountsOnlyWhenItWasNotThereBefore() {
        #expect(Computer.arrived("See you at six", field: "See you at six", inside: { false }, since: ""))
        #expect(Computer.arrived("See you at six", field: "", inside: { true }, since: ""), "Some boxes keep their text in a part of them")
        #expect(!Computer.arrived("See you", field: "See you", inside: { true }, since: "See you"), "It was there before")
        #expect(Computer.arrived("See you", field: "See you See you", inside: { true }, since: "See you"))
        #expect(!Computer.arrived("See you", field: nil, inside: { false }, since: ""))
    }

    @MainActor @Test func aBoxIsWatchedAfterAPressOnlyWhileItHoldsTextOfTheSameRequest() async {
        let box = NSScrollView(frame: CGRect(x: 20, y: 20, width: 260, height: 80)), input = NSTextView(frame: CGRect(x: 0, y: 0, width: 260, height: 80))
        input.setAccessibilityLabel("Watched note")
        input.string = "Swing at 58 percent"
        box.documentView = input
        let window = OwnWindow.open(box)
        defer { window.orderOut(nil) }
        guard let field = await Task.detached(operation: { AXElement.app(getpid()).firstDescendant { $0.role == kAXTextAreaRole && $0.label == "Watched note" } }).value
        else { return #expect(Bool(false), "No box") }
        let request = UUID(), typed = Computer.Typed(box: field, request: request)
        #expect(await Task.detached { Computer.filledBox(typed, in: request)?.element == field }.value, "It holds text")
        #expect(await Task.detached { Computer.filledBox(typed, in: UUID()) == nil }.value, "A later request doesn't wait for an earlier one's text")
        input.string = " \n"
        #expect(await Task.detached { Computer.filledBox(typed, in: request) == nil }.value, "Nothing to take")
        #expect(Computer.filledBox(nil, in: request) == nil)
    }

    @MainActor @Test func aPressOnAButtonThatIsOffSendsNothing() async {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 100))
        let off = NSButton(title: "Send off", target: nil, action: nil), on = NSButton(title: "Send on", target: nil, action: nil)
        (off.frame, on.frame, off.isEnabled) = (CGRect(x: 0, y: 0, width: 100, height: 24), CGRect(x: 120, y: 0, width: 100, height: 24), false)
        view.addSubview(off)
        view.addSubview(on)
        let window = OwnWindow.open(view)
        defer { window.orderOut(nil) }
        let buttons = await Task.detached { ["Send off", "Send on"].map { name in AXElement.app(getpid()).firstDescendant { $0.role == kAXButtonRole && $0.label == name } } }.value
        #expect(await Task.detached { Computer.isOff(buttons[0]) && !Computer.isOff(buttons[1]) && !Computer.isOff(nil) }.value)
    }

    @MainActor @Test func theAIUsesOnlyNumbersItWasGiven() async {
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        for step in 0..<6 {
            let button = NSButton(title: "Given \(step)", target: nil, action: nil)
            button.frame = CGRect(x: 0, y: step * 30, width: 100, height: 24)
            view.addSubview(button)
        }
        let window = OwnWindow.open(view)
        defer { window.orderOut(nil) }
        let app = App(pid: getpid(), name: "Test", bundle: "", isBrowser: false, engine: nil)
        func read() async -> Computer.Shown? {
            await Task.detached {
                guard let place = AXElement.app(getpid()).firstDescendant(where: { $0.role == kAXButtonRole && $0.label.hasPrefix("Given ") })?.element(kAXWindowAttribute)
                else { return nil }
                let reading = Reading.window(place, focus: nil)
                return Computer.Shown(app: app, reading: reading, order: reading.tree.snapshot(app: "Test", window: "", area: .infinite).order)
            }.value
        }
        guard let first = await read() else { return #expect(Bool(false), "The window wasn't read") }
        let given = [2: first.reading.elements[first.order[1]]]
        #expect(Computer.isGiven(2, given, in: first))
        #expect(!Computer.isGiven(3, given, in: first) && !Computer.isGiven(40, given, in: first))
        func greyedOut(_ action: Action) async -> Problem? { await Task.detached { Computer.greyedOut(action, given, in: first) }.value }
        #expect(await greyedOut(.press(control: 2)) == nil)
        let label = first.reading.tree.label(first.order[1])
        view.subviews.lazy.compactMap { $0 as? NSButton }.first { $0.title == label }?.isEnabled = false
        #expect(await greyedOut(.press(control: 2)) == .greyedOut(2, label))
        #expect(await greyedOut(.read(control: 2)) == nil)
        #expect(await greyedOut(.press(control: 3)) == nil, "Only a number she was given")
        let moved = first.reading.tree.label(first.order[0])
        view.subviews.first { ($0 as? NSButton)?.title == moved }?.removeFromSuperview()
        guard let second = await read() else { return #expect(Bool(false), "The window wasn't read") }
        #expect(!Computer.isGiven(2, given, in: second), "Number 2 is another button now")
        var (renumbered, shown, found) = (given, second, [AXElement]())
        guard let now = Computer.renumber(2, &renumbered, &found, in: &shown) else { return #expect(Bool(false), "The button is still there") }
        #expect(now != 2 && shown.reading.elements[shown.order[now - 1]] == given[2] && Computer.isGiven(now, renumbered, in: shown))
        #expect(renumbered[2] == nil, "The old number is gone")
        var gone = [1: first.reading.elements[first.order[0]]]
        #expect(Computer.renumber(1, &gone, &found, in: &shown) == nil, "A removed button gets no new number")
    }

    @Test func onlyMacOSsOwnProgramsCountAsItsPrompts() {
        for path in [
            "/System/Library/CoreServices/UserNotificationCenter.app/Contents/MacOS/UserNotificationCenter", "/System/Library/CoreServices/CoreServicesUIAgent.app/Contents/MacOS/CoreServicesUIAgent",
            "/System/Library/Frameworks/Security.framework/Versions/A/MachServices/SecurityAgent.bundle/Contents/MacOS/SecurityAgent",
            "/System/Library/Frameworks/LocalAuthentication.framework/Support/coreautha.bundle/Contents/MacOS/coreautha",
        ] { #expect(Desktop.isMacPrompt(program: path), "\(path)") }
        for path in ["/Applications/SecurityAgent.app/Contents/MacOS/SecurityAgent", "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", "/tmp/System/Library/SecurityAgent", ""] {
            #expect(!Desktop.isMacPrompt(program: path), "\(path)")
        }
        #expect(!Desktop.isMacPrompt(getpid()))
    }

    @MainActor @Test func missionControlIsKnownByTheDocksWindowsOverAWholeDisplay() {
        let dock: pid_t = 500, main = CGRect(x: 0, y: 0, width: 1512, height: 982), side = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        func window(_ owner: pid_t, _ layer: Int, _ frame: CGRect) -> [String: Any] {
            [kCGWindowOwnerPID as String: owner, kCGWindowLayer as String: layer, kCGWindowBounds as String: frame.dictionaryRepresentation]
        }
        let desktop = [window(dock, 20, main), window(dock, Int(CGWindowLevelForKey(.desktopWindow)), main), window(900, 0, main), window(901, 18, main)]
        let overlay = [window(dock, 18, main), window(dock, 0, main)]
        #expect(!Desktop.showsMissionControl(desktop, dock: dock, displays: [main, side]))
        #expect(Desktop.showsMissionControl(desktop + overlay, dock: dock, displays: [main, side]))
        #expect(Desktop.showsMissionControl(desktop + [window(dock, 18, side), window(dock, 0, side)], dock: dock, displays: [main, side]))
        #expect(!Desktop.showsMissionControl(desktop + [window(dock, 0, main)], dock: dock, displays: [main]), "One layer alone")
        #expect(!Desktop.showsMissionControl(desktop + [window(dock, 18, main)], dock: dock, displays: [main]), "One layer alone")
        let stack = CGRect(x: 1200, y: 400, width: 300, height: 500)
        #expect(!Desktop.showsMissionControl(desktop + [window(dock, 18, stack), window(dock, 0, stack)], dock: dock, displays: [main]), "Not over a whole display")
        #expect(!Desktop.showsMissionControl(desktop + overlay, dock: nil, displays: [main]))
    }

    @Test func anAppThatEmbedsChromiumIsWokenLikeAChromiumBrowser() {
        let embedding = ["Chromium Embedded Framework.framework", "Player Helper (GPU).app", "Player Helper (Renderer).app", "Player Helper.app"]
        #expect(Desktop.engine(embedding, isBrowser: false) == .chromium, "Its pages are read only once it is woken")
        #expect(Desktop.engine(["Brave Browser Framework.framework", "Sparkle.framework"], isBrowser: true) == .chromium)
        #expect(Desktop.engine(["Editor Framework.framework"], isBrowser: false) == nil, "A framework named alike in an app that isn't a browser")
        #expect(Desktop.engine(["Electron Framework.framework", "Squirrel.framework"], isBrowser: false) == .electron, "Electron is woken its own way")
        #expect(Desktop.engine([], isBrowser: true, isGecko: true) == .gecko, "Firefox and its relatives show only the window's buttons until woken")
        #expect(Desktop.engine(["Sparkle.framework"], isBrowser: false) == nil && Desktop.engine([], isBrowser: true) == nil)
    }

    @MainActor @Test func picturesKeepHerOrdinaryWindowsAndLeaveOutWhatOnlyCoversTheScreen() {
        func window(_ style: NSWindow.StyleMask, _ level: NSWindow.Level = .normal) -> (NSWindow, CGWindowID) {
            let window = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 90, height: 60), styleMask: style, backing: .buffered, defer: false)
            (window.level, window.isReleasedWhenClosed) = (level, false)
            return (window, CGWindowID(window.windowNumber))
        }
        let settings = window([.titled]), backdrop = window([.borderless, .nonactivatingPanel]), pill = window([.titled], .statusBar), own = ScreenCapture.ownWindows
        #expect(own.contains(settings.1) && !own.contains(backdrop.1) && !own.contains(pill.1))
    }

    @MainActor @Test func openingMissionControlItselfDoesNotCloseItFirst() async {
        let apps = ["Mission Control": URL(filePath: "/System/Applications/Mission Control.app"), "Safari": URL(filePath: "/Applications/Safari.app")]
        #expect(Desktop.isMissionControl(.app("Mission Control"), among: apps))
        #expect(await Desktop.isMissionControl(.app("Mission Control"), among: Desktop.installed()), "As this Mac lists it")
        #expect(Desktop.isMissionControl(.app("Folder"), among: ["Folder": URL(filePath: "/System/Applications/Mission Control.app", directoryHint: .isDirectory)]))
        #expect(Desktop.isMissionControl(.app("Control"), among: ["Control": URL(filePath: "/System/Applications/../Applications/Mission Control.app")]))
        #expect(!Desktop.isMissionControl(.app("Safari"), among: apps))
        #expect(!Desktop.isMissionControl(.folder(URL(filePath: "/System/Applications")), among: apps))
    }

    @MainActor @Test func anAppKitSliderIsSetByItsValueAndTheAppHearsIt() async {
        let heard = Heard()
        let view = NSView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        for (frame, isVertical) in [(CGRect(x: 20, y: 20, width: 240, height: 20), false), (CGRect(x: 270, y: 20, width: 20, height: 150), true)] {
            let slider = NSSlider(value: 50, minValue: 0, maxValue: 100, target: heard, action: #selector(Heard.slid))
            (slider.frame, slider.isVertical) = (frame, isVertical)
            view.addSubview(slider)
        }
        let window = OwnWindow.open(view)
        defer { window.orderOut(nil) }
        let misses = await Task.detached { () -> [String] in
            let sliders = AXElement.app(getpid()).descendants().filter { $0.role == kAXSliderRole }
            var misses = Set(sliders.compactMap { Slider($0)?.isVertical }) == [true, false] ? [] : ["found \(sliders.count) sliders"]
            for element in sliders {
                for share in [0, 1, 0.23] {
                    guard Slider.set(element, to: share), let now = Slider(element), now.knob != nil, let knob = now.knobPoint else {
                        misses.append("\(share) wasn't set")
                        continue
                    }
                    let aimed = now.point(at: share), off = hypot(knob.x - aimed.x, knob.y - aimed.y)
                    if !now.isAt(share) || off > 1.5 { misses.append("\(share): \(now.value ?? -1), the knob \(off) px from where it was aimed") }
                }
                let listed = Reading.node(element).value
                if listed != "23%" { misses.append("listed as \(listed ?? "nothing")") }
            }
            return misses
        }.value
        #expect(misses.isEmpty, "\(misses)")
        #expect(heard.values == [0, 100, 23, 0, 100, 23], "The app hears every value she sets")
    }

    @Test func aSliderIsAimedFromItsOwnFrame() {
        let bare = Slider(frame: CGRect(x: 100, y: 50, width: 200, height: 10))
        #expect(bare.point(at: 0.41) == CGPoint(x: 182, y: 55), "Without a knob, the frame's ends")
        #expect(bare.point(at: 0) == CGPoint(x: 100, y: 55) && bare.point(at: 1) == CGPoint(x: 299, y: 55), "Inside its far edge, where a click still finds it")
        #expect(bare.point(at: 1.4) == bare.point(at: 1) && bare.point(at: -1) == bare.point(at: 0), "Never past its ends")
        let knobbed = Slider(frame: CGRect(x: 100, y: 50, width: 220, height: 20), knob: CGRect(x: 150, y: 52, width: 20, height: 16))
        #expect(knobbed.point(at: 0) == CGPoint(x: 110, y: 60) && knobbed.point(at: 0.5) == CGPoint(x: 210, y: 60) && knobbed.point(at: 1) == CGPoint(x: 310, y: 60))
        #expect(knobbed.knobPoint == CGPoint(x: 160, y: 60))
        let upright = Slider(frame: CGRect(x: 10, y: 100, width: 20, height: 120), knob: CGRect(x: 12, y: 150, width: 16, height: 20), isVertical: true)
        #expect(upright.point(at: 0) == CGPoint(x: 20, y: 210) && upright.point(at: 1) == CGPoint(x: 20, y: 110), "Up is more")
        #expect(Slider(frame: CGRect(x: 0, y: 0, width: 100, height: 10), value: 25, range: 0...100).knobPoint == CGPoint(x: 25, y: 5), "A knob it can't see is where its value puts it")
        #expect(Slider(frame: CGRect(x: 0, y: 0, width: 100, height: 10)).knobPoint == nil)
        #expect(SlideWay.chosen(onPage: false) == [.value, .click, .drag] && SlideWay.chosen(onPage: true) == [.click, .drag])
        let shut = Slider.approaches(to: CGRect(x: 100, y: 50, width: 0, height: 14))
        #expect(shut == [CGPoint(x: 100, y: 57), CGPoint(x: 96, y: 57), CGPoint(x: 104, y: 57), CGPoint(x: 100, y: 46), CGPoint(x: 100, y: 68)], "A slider that opens on hover is approached from its middle, then each side")
    }

    @Test func aSliderSaysWhereItLanded() {
        let seek = Slider(frame: .zero, value: 90, range: 0...220, shown: "1:30 of 3:40")
        #expect(seek.at == "40.9%, 1:30 of 3:40" && seek.value(at: 0.5) == 110)
        #expect(seek.landed == "now at 40.9%, 1:30 of 3:40")
        #expect(Slider(frame: .zero, value: 0.25, range: 0...1, shown: "25%").at == "25%")
        #expect(Slider(frame: .zero, value: 61, range: 0...100, shown: "61").at == "61%")
        #expect(Slider(frame: .zero, value: 7.5).at == "7.5" && Slider(frame: .zero).at == nil)
        #expect(Slider(frame: .zero, shown: "Loud").at == "Loud", "Words alone still say where it is")
        #expect(Slider(frame: .zero).landed == "done, but where it landed can't be read")
        #expect(Slider(frame: .zero, value: 7.5).landed == "done, but where it landed can't be read", "A value with no range doesn't say where it is on the slider")
        #expect(Slider(frame: .zero, value: 61.3, range: 0...100).isAt(0.61) && !Slider(frame: .zero, value: 50, range: 0...100).isAt(0.61))
    }

    @Test func aSliderLandsOnlyWhenItCoversMostOfTheWay() {
        let before = Slider(frame: .zero, value: 50, range: 0...100)
        func landed(_ value: Double) -> Bool? { Slider(frame: .zero, value: value, range: 0...100).hasLanded(from: before, toward: 0.61) }
        #expect(landed(61) == true && landed(58) == true && landed(63) == true)
        #expect(landed(55) == false, "Closer isn't enough: a playing video creeps closer on its own")
        #expect(landed(50.2) == false && landed(40) == false, "Too little, or away from it")
        #expect(landed(72) == true, "Past it is still a move, aimed again from there")
        #expect(Slider(frame: .zero, value: 8).hasLanded(from: Slider(frame: .zero, value: 7), toward: 0.61) == nil, "With no range a creep looks like a landing")
        #expect(Slider(frame: .zero).hasLanded(from: Slider(frame: .zero), toward: 0.61) == nil, "Nothing to read, nothing to tell")
    }

    @Test func aMissIsAimedAgainFromWhereItLanded() throws {
        func again(_ value: Double, toward wanted: Double, on frame: CGRect = CGRect(x: 0, y: 0, width: 200, height: 10)) throws -> Double {
            try #require(Slider(frame: frame, value: value, range: 0...100).reaim(wanted, toward: wanted))
        }
        #expect(abs(try again(25, toward: 0.3) - 0.34) < 0.0001, "Short at 25%: the track starts a tenth in from each end")
        #expect(abs(try again(76.25, toward: 0.71) - 0.668) < 0.0001)
        #expect(abs(try again(47, toward: 0.5) - 0.53) < 0.0001, "Near the middle the ends tell nothing, so it shifts by the miss")
        let volume = CGRect(x: 0, y: 0, width: 64, height: 14)
        #expect(abs(try again(0, toward: 0.04, on: volume) - 0.132) < 0.0001, "Stuck at an end, the track is taken to start half the slider's thickness in")
        #expect(abs(try again(100, toward: 0.97, on: volume) - 0.876) < 0.0001)
        #expect(try again(95, toward: 1) == 1, "Never past its ends")
        let upright = Slider(frame: CGRect(x: 0, y: 0, width: 22, height: 74), knob: CGRect(x: 3, y: 70, width: 16, height: 8), isVertical: true, value: 0, range: 0...100)
        #expect(abs(try #require(upright.reaim(0.04, toward: 0.04)) - 0.132) < 0.0001, "A knob the Mac shows too small leaves the track's real start unknown, so the same step in")
        #expect(Slider(frame: volume).reaim(0.5, toward: 0.5) == nil)
        let stepped = try #require(Slider(frame: CGRect(x: 0, y: 0, width: 74, height: 22), value: 7.9, range: 0...100).reaim(0.132, toward: 0.04))
        #expect(abs(stepped - 0.0979) < 0.0005, "After a step in from an end, the miss is measured from that step's own aim")
    }

    @Test func aSlideTriesTheNextWayOnlyWhileTheSliderStays() async throws {
        let dragged = Stand(at: 50, heeds: [.drag])
        #expect(try await dragged.slide(to: 0.61).isAt(0.61) && dragged.moves.map(\.way) == [.value, .click, .drag])
        let set = Stand(at: 50, heeds: [.value, .click, .drag])
        #expect(try await set.slide(to: 0.614).isAt(0.614) && set.moves.map(\.way) == [.value], "The first way that lands is the last")
        let there = Stand(at: 61, heeds: [.value])
        #expect(try await there.slide(to: 0.61).isAt(0.61) && there.moves.isEmpty)
        let stuck = Stand(at: 50, heeds: [])
        #expect(try await stuck.slide(to: 0.61) == .stayed(Slider(frame: stuck.frame, value: 50, range: 0...100)) && stuck.moves.map(\.way) == [.value, .click, .drag])
        let blind = Stand(at: nil, heeds: [])
        #expect(try await blind.slide(to: 0.61) == .moved(Slider(frame: blind.frame)) && blind.moves.map(\.way) == [.value, .click], "Nothing to read: the first move by hand is all she can do")
        let gone = Stand(at: 50, heeds: [.click])
        gone.vanishes = true
        #expect(try await gone.slide(to: 0.61, by: [.click, .drag]) == .stayed(nil) && gone.moves.count == 1)
    }

    @Test func aCreepingSeekBarIsntALanding() async throws {
        let playing = Stand(at: 0, heeds: [], creep: 0.25)
        let landing = try await playing.slide(to: 0.61, by: [.click, .drag])
        #expect(playing.moves.map(\.way) == [.click, .drag], "Each way is tried once, and a creep is never aimed again")
        guard case .stayed(let now?) = landing else {
            Issue.record("\(landing)")
            return
        }
        #expect((now.value ?? 0) > 10, "The failure says where it is now, not where it started")
        let seeking = Stand(at: 0, heeds: [.click], creep: 0.25)
        #expect(try await seeking.slide(to: 0.61, by: [.click, .drag]).share.map { abs($0 - 0.61) < 0.01 } == true && seeking.moves.allSatisfy { $0.way == .click })
    }

    @Test func aMissByHandIsAimedAgainAtMostTwice() async throws {
        let inset = Stand(at: 50, inset: 0.1, heeds: [.click])
        #expect(try await inset.slide(to: 0.3, by: [.click, .drag]).isAt(0.3) && inset.moves.count == 2 && abs((inset.moves.last?.aim ?? 0) - 0.34) < 0.0001)
        let pinned = Stand(at: 50, inset: 6 / 64, heeds: [.drag], frame: CGRect(x: 0, y: 0, width: 64, height: 14))
        let low = try await pinned.slide(to: 0.04, by: [.click, .drag])
        #expect(low.share.map { abs($0 - 0.04) < 0.005 } == true && pinned.moves.map(\.way) == [.click, .drag, .drag, .drag], "\(low)")
        let small = Stand(at: 50, inset: 0.063, heeds: [.drag], frame: CGRect(x: 0, y: 0, width: 74, height: 22))
        let bottom = try await small.slide(to: 0.04, by: [.drag])
        #expect(bottom.share.map { abs($0 - 0.04) < 0.005 } == true && small.moves.count == 3, "Stuck at the end, stepped in past it, then aimed from there: \(bottom)")
        let stepped = Stand(at: 50, inset: 0.1, heeds: [.click], step: 10)
        #expect(try await stepped.slide(to: 0.43, by: [.click]).share == 0.4 && stepped.moves.count == 2, "Not again once a move changes nothing")
        let set = Stand(at: 50, heeds: [.value], step: 10)
        #expect(try await set.slide(to: 0.43).share == 0.4 && set.moves.count == 1, "A value set is never aimed again")
    }

    @Test func stopStopsASlideBeforeItsNextMove() async {
        for stopsAfter in 0...2 {
            let (ways, stopped) = await Task { () -> ([SlideWay], Bool) in
                let stand = Stand(at: 50, inset: 0.1, heeds: [.click, .drag])
                stand.stopsAfter = stopsAfter
                do {
                    _ = try await stand.slide(to: 0.3, by: [.click, .drag])
                    return (stand.moves.map(\.way), false)
                } catch { return (stand.moves.map(\.way), error is CancellationError) }
            }.value
            #expect(stopped && ways == Array(repeating: .click, count: stopsAfter), "Stopped after \(stopsAfter): \(ways)")
        }
    }

    @Test func aYesStandsWhileASliderMovesOnItsOwn() {
        let app = App(pid: 1, name: "Safari", bundle: "com.apple.Safari", isBrowser: true, engine: nil)
        func aim(_ role: String, _ value: String) -> Computer.Aim {
            var context = ActionContext(.ai, said: "skip to 1:30", app: app.name, site: "www.youtube.com")
            context.target = .init(role, "Seek slider")
            context.target?.value = value
            return Computer.Aim(action: .slide(control: 4, percent: 40.9), app: app, context: context)
        }
        #expect(aim("slider", "40.9%, 1:30 of 3:40").isSame(as: aim("slider", "41.4%, 1:31 of 3:40")))
        #expect(!aim("pop-up button", "Small").isSame(as: aim("pop-up button", "Large")), "Other values still count")
    }

    @Test func sheOpensNoAppToWriteInIt() async {
        let name = "No Such App \(UUID())", request = Computer.Request(origin: .ai, words: UserRequest("tell it hello"))
        await #expect(throws: Problem("\(name) isn't open. Open it first, then I can write in it.")) {
            try await Computer().aimToWrite(name, "Hello", send: false, request)
        }
    }

    @Test func aStoppedStepTellsWhetherItHadBegun() async {
        func ends(_ actions: [Action], by origin: ActionContext.Origin, isStoppedFirst: Bool = false, cover: @escaping @Sendable () async throws -> Void) async -> (isBegun: Bool?, locks: Int) {
            let locks = Mutex(0), computer = Computer(cover: cover, lock: { locks.withLock { $0 += 1 } })
            let outcome = await Task {
                if isStoppedFirst { withUnsafeCurrentTask { $0?.cancel() } }
                return await computer.run(actions[...], Computer.Request(origin: origin, words: UserRequest("Lock the Mac and cover the screen")))
            }.value
            let isBegun: Bool? = if case .stopped(let isBegun) = outcome { isBegun } else { nil }
            return (isBegun, locks.withLock { $0 })
        }
        for origin in [ActionContext.Origin.user, .ai] {
            for actions in [[Action.lock], [.cover, .lock], [.wait(milliseconds: 1), .lock]] { #expect(await ends(actions, by: origin, isStoppedFirst: true, cover: {}) == (false, 0), "\(actions)") }
            #expect(await ends([.cover, .lock], by: origin) { withUnsafeCurrentTask { $0?.cancel() } } == (true, 0), "The cover came up")
            #expect(await ends([.cover, .lock], by: origin) { throw CancellationError() } == (true, 0), "The cover was on its way")
            #expect(await ends([.cover, .lock], by: origin) {} == (nil, 1))
        }
    }

    @Test func sheOpensAClosedAppOnlyToBringItToTheFront() async {
        let name = "No Such App \(UUID())", request = Computer.Request(origin: .ai, words: UserRequest("put it on the left")), computer = Computer()
        for place in [Action.Placement.left, .right, .full, .fullScreen, .windowed] {
            await #expect(throws: Problem("\(name) isn't open. Open it first, then I can arrange it."), "\(place)") {
                try await computer.aim(.window(app: name, place), request)
            }
        }
        await #expect(throws: Problem("\(name) isn't open, so there's nothing to minimize.")) { try await computer.aim(.window(app: name, .minimize), request) }
        await #expect(throws: Problem("I can't find “\(name)”."), "Bringing it to the front opens it, as the gate judges an open") {
            try await computer.aim(.window(app: name, .front), request)
        }
    }

    @Test func theAIDoesNothingInAnAppSheNeverLooksAt() {
        let anywhere: [Action] = [.open("Notes"), .wait(milliseconds: 500), .window(app: "1Password", .left)]
        let nowhere: [Action] = [
            .key(KeyCombo([.cmd], "c")), .copy, .paste, .menu(["Edit", "Copy"]), .type(control: nil, text: "x"), .write(app: "1Password", text: "x", send: false),
            .press(control: 1), .click(x: 1, y: 1, .left), .scroll(control: nil, .down, pixels: 100), .glide(control: nil, Glide(.down, speed: 80)), .drag(fromX: 1, fromY: 1, toX: 2, toY: 2), .hover(control: 1),
            .select(control: 1, option: "x"), .read(control: 1), .run("ls"), .slide(control: 1, percent: 50),
        ]
        for action in anywhere + nowhere {
            #expect(Computer.mayAct(action, from: .ai, inHiddenApp: true) == anywhere.contains(action))
            #expect(Computer.mayAct(action, from: .ai, inHiddenApp: false))
            #expect(Computer.mayAct(action, from: .user, inHiddenApp: true))
        }
    }

    @Test func aYesStandsWhileOnlyLiveTextAroundItChanges() {
        let app = App(pid: 1, name: "Brave Browser", bundle: "com.brave.Browser", isBrowser: true, engine: .chromium)
        func aim(page: String, nearby: String, label: String = "WhatsApp") -> Computer.Aim {
            var context = ActionContext(.ai, said: "open the first tab", app: app.name, site: "www.tradingview.com")
            context.window = page
            context.target = .init("tab", label, nearby: nearby, isWeb: false)
            context.focus = .init(Snapshot.page, page, nearby: nearby)
            return Computer.Aim(action: .click(x: 20, y: 30, .left), app: app, context: context)
        }
        let asked = aim(page: "BTCUSD 44,426.73 ▼ −0.8%", nearby: "44,426.73")
        #expect(aim(page: "BTCUSD 44,431.02 ▲ +0.1%", nearby: "44,431.02").isSame(as: asked))
        #expect(!aim(page: "BTCUSD 44,431.02 ▲ +0.1%", nearby: "44,431.02", label: "Gmail").isSame(as: asked))
    }

    private static let writer = App(pid: 1, name: "TextEdit", bundle: "com.apple.TextEdit", isBrowser: false, engine: nil)
    private static let saveButton = AXElement(AXUIElementCreateApplication(1)), otherButton = AXElement(AXUIElementCreateApplication(2))

    private static func press(_ control: Int = 7, on element: AXElement = saveButton, _ change: (inout ActionContext) -> Void = { _ in }) -> Computer.Aim {
        var context = ActionContext(.ai, said: "save it and close it", app: writer.name)
        context.target = .init("button", "Save", isWeb: false)
        context.focus = .init("text area", "Letter", isWeb: false)
        context.focus?.value = "Dear Amy"
        change(&context)
        return Computer.Aim(action: .press(control: control), app: writer, context: context, element: element)
    }

    @Test func aYesStandsWhileTheCursorMoves() {
        let asked = Self.press()
        #expect(Self.press { $0.focus = nil }.isSame(as: asked, for: .unclear) && Self.press { $0.focus?.label = "Title" }.isSame(as: asked, for: nil))
        let rewritten = Self.press { $0.focus?.value = "Dear Bo" }, renamed = Self.press { $0.target?.label = "Delete" }
        for risk in [Risk.send, .pay, .erase, .password] { #expect(!rewritten.isSame(as: asked, for: risk), "\(risk)") }
        #expect(!renamed.isSame(as: asked, for: .unclear))
        func key(_ box: String) -> Computer.Aim {
            var context = ActionContext(.ai, said: "press return", app: Self.writer.name)
            context.focus = .init("text field", box, isWeb: false)
            return Computer.Aim(action: .key(KeyCombo([], "return")), app: Self.writer, context: context)
        }
        #expect(!key("Search").isSame(as: key("Name"), for: .unclear), "A key goes where the cursor is")
    }

    @Test func aYesThatDidNothingStandsForTheSameStepOnly() {
        let request = UUID(), page = URL(string: "https://mail.example/1")
        func message(_ text: String = "See you at six", to people: [String] = ["Amy"], at address: URL? = page) -> Computer.Aim {
            Self.press {
                ($0.recipients, $0.address) = (people, address)
                $0.focus?.value = text
            }
        }
        let kept = Computer.KeptYes(to: message(), .send, request)
        #expect(kept?.covers(message(), .send, request) == true)
        #expect(kept?.covers(message("See you at seven"), .send, request) == false && kept?.covers(message(to: ["Bo"]), .send, request) == false)
        #expect(kept?.covers(message(to: ["Amy", "Bo"]), .send, request) == false && kept?.covers(message(to: []), .send, request) == false)
        #expect(kept?.covers(message(at: URL(string: "https://mail.example/2")), .send, request) == false, "Another page")
        #expect(kept?.covers(message(), .send, UUID()) == false, "Another request")
        #expect(kept?.covers(message(), .unclear, request) == false)

        let pressing = Computer.KeptYes(to: Self.press(), .unclear, request), renamed = Self.press { $0.target?.label = "Delete" }
        #expect(pressing?.covers(Self.press(9), .unclear, request) == true, "The same control under a new number")
        #expect(pressing?.covers(Self.press(on: Self.otherButton), .unclear, request) == false, "Another control under the same number")
        #expect(pressing?.covers(renamed, .unclear, request) == false)
        #expect(pressing?.covers(Self.press { $0.said = "close it without saving" }, .unclear, request) == false, "The user said more since")
        #expect(pressing?.covers(Self.press { $0.app = "Pages" }, .unclear, request) == false)
        for risk in [Risk.pay, .erase, .password, .command] { #expect(Computer.KeptYes(to: Self.press(), risk, request) == nil, "\(risk) is asked about every time") }
    }

    @Test func aYesDoesNotCoverAMessageThatChangedSince() {
        let app = App(pid: 1, name: "Brave Browser", bundle: "com.brave.Browser", isBrowser: true, engine: .chromium)
        func aim(_ message: String, to person: String = "Lena") -> Computer.Aim {
            var context = ActionContext(.ai, said: "send it", app: app.name, site: "web.whatsapp.com")
            context.recipients = [person]
            context.focus = .init("text area", "Type a message to \(person)")
            context.focus?.value = message
            return Computer.Aim(action: .key(KeyCombo([], "return")), app: app, context: context)
        }
        let asked = aim("See you at six ❤️")
        #expect(aim("See you at six ❤️").isSame(as: asked))
        #expect(!aim("See you at six ❤️See you at six ❤️").isSame(as: asked), "A second copy showed late")
        #expect(!aim("").isSame(as: asked))
        #expect(!aim("See you at six ❤️", to: "Amy").isSame(as: asked))
    }

    @Test func onlyATabWithNoAddressAndNoPageCountsAsBlank() {
        let bar = ScreenTree.Node("AXTextField", description: "Address and search bar", placeholder: "Search or enter address")
        #expect(Computer.isBlankTab("", bar, page: URL(string: "chrome://newtab/")))
        #expect(Computer.isBlankTab("Search or enter address", bar, page: URL(string: "about:home")), "A browser may give its hint as the text")
        #expect(Computer.isBlankTab("", bar, page: nil), "A start page may be no page at all")
        #expect(!Computer.isBlankTab("best pizza in", bar, page: URL(string: "chrome://newtab/")), "What you were typing stays")
        #expect(!Computer.isBlankTab("chrome://settings", bar, page: URL(string: "chrome://settings/")))
        #expect(!Computer.isBlankTab("example.com", bar, page: URL(string: "https://example.com/")))
        #expect(!Computer.isBlankTab("", bar, page: URL(string: "https://example.com/")), "You cleared the bar of an open page")
        #expect(!Computer.isBlankTab("", bar, page: URL(string: "FILE:///tmp/a.html")))
    }

    @Test func aBarThatCompletedTheAddressDoesNotHoldIt() {
        #expect(Computer.holdsOnly("https://example.com/a", "https://example.com/a"))
        #expect(!Computer.holdsOnly("https://example.com/a", "https://example.com/a/longer"))
        #expect(!Computer.holdsOnly("https://example.com/a", nil))
    }

    @Test func aPageIsOnItsWayWhileTheBarHoldsItsAddressAndTheTabDoesNotShowIt() {
        let link = "https://www.example.com/results?search_query=piano+music", old = URL(string: "https://example.org/form")!
        func stage(_ page: String?, _ bar: String?, from before: URL? = nil, to address: String? = link) -> Visit.Stage {
            Visit(address: address, before: before).stage(page: page.flatMap { URL(string: $0) }, bar: bar)
        }
        for bar in [link, "example.com/results?search_query=piano+music", "example.com"] {
            #expect(stage("chrome://newtab/", bar) == .onItsWay && stage(nil, bar) == .onItsWay, "\(bar)")
            #expect(stage(old.absoluteString, bar, from: old) == .onItsWay, "The page before it is still there")
            #expect(stage(link, bar) == .there)
        }
        #expect(stage("https://consent.example.net/", "consent.example.net", from: old) == .there, "The site sent her on")
        #expect(stage("https://example.com/", "example.com", from: URL(string: "https://example.com/"), to: "https://www.example.com") == .there, "It was open already")
        #expect(stage("chrome://newtab/", "") == .unknown && stage(nil, nil) == .unknown, "It was a download, or you emptied the bar")
        #expect(stage("chrome://newtab/", "Search or enter address") == .unknown && stage("chrome://newtab/", "best pizza in") == .unknown)
        #expect(stage(old.absoluteString, "piano music", from: old, to: nil) == .unknown, "Words to search for are no address")
    }

    @Test func aPressedLinksPageIsOnItsWayUntilTheTabShowsAnotherOne() {
        let old = URL(string: "https://example.org/list?page=1")!
        func visit(_ link: String) -> Visit? { Visit(link: URL(string: link)!, from: old) }
        for link in ["https://example.org/list?page=2", "https://example.org/", "http://localhost:8080/a", "https://example.net/a#b"] {
            for bar in [old.absoluteString, link, nil] {
                #expect(visit(link)?.stage(page: old, bar: bar) == .onItsWay, "\(link)")
                #expect(visit(link)?.stage(page: nil, bar: bar) == .onItsWay, "Its new tab is still empty")
                #expect(visit(link)?.stage(page: URL(string: "https://example.com/sign-in"), bar: bar) == .there, "The site sent her on")
            }
        }
        for link in ["https://example.org/list?page=1#top", "https://example.org/list?page=1", "mailto:amy@example.org", "javascript:void(0)"] { #expect(visit(link) == nil, "\(link)") }
        #expect(Visit(link: URL(string: "https://example.org/")!, from: nil) == nil, "Not in a page")
    }

    @Test func aBrowserThatAsksSomethingIsNotLoading() {
        var tree = ScreenTree()
        let window = tree.add(ScreenTree.Node("AXWindow"))
        #expect(tree.isWithoutItsPage(isBrowser: true) && !tree.isWithoutItsPage(isBrowser: false))
        tree.add(ScreenTree.Node("AXGroup", subrole: "AXDialog", title: "Do you want to allow downloads?"), to: window)
        #expect(!tree.isWithoutItsPage(isBrowser: true))
    }

    @Test func aWindowThatKeptItsWordsIsNotEmptyAfterAPress() {
        func isFilled(_ words: Int, before: Int?, after hope: Readiness.Hope = .maybe, asks: Bool = false) -> Bool {
            func sights(_ words: Int, asks: Bool = false) -> Sights {
                var tree = ScreenTree()
                let window = tree.add(ScreenTree.Node("AXWindow"))
                for word in 0..<words { tree.add(ScreenTree.Node("AXStaticText", value: "\(word)"), to: window) }
                if asks { tree.add(ScreenTree.Node("AXSheet"), to: window) }
                return Sights(tree, isBrowser: false)
            }
            return sights(words, asks: asks).isFilled(since: before.map { sights($0) }, after: hope)
        }
        #expect(isFilled(40, before: 40) && isFilled(5, before: 40) && isFilled(3, before: 3) && isFilled(5, before: nil))
        #expect(!isFilled(1, before: 40) && !isFilled(0, before: 3) && !isFilled(4, before: nil))
        #expect(!isFilled(40, before: 40, after: .sure), "The old page's words don't tell whether the new one has come")
        #expect(isFilled(0, before: 40, asks: true) && isFilled(0, before: 40, after: .sure, asks: true))
    }

    @Test func aNewControlOutsideThePageIsNews() {
        func news(_ change: (inout ScreenTree, _ window: Int, _ page: Int) -> Void) -> Bool {
            var before = ScreenTree()
            let window = before.add(ScreenTree.Node("AXWindow")), page = before.add(ScreenTree.Node("AXWebArea"), to: window)
            before.add(ScreenTree.Node("AXButton", title: "Reload"), to: window)
            before.add(ScreenTree.Node("AXStaticText", value: "1"), to: page)
            var now = before
            change(&now, window, page)
            return Sights(now, isBrowser: true).isNews(since: Sights(before, isBrowser: true))
        }
        #expect(!news { _, _, _ in })
        #expect(!news { tree, window, _ in tree.add(ScreenTree.Node("AXStaticText", value: "http://example.org/a"), to: window) }, "The address the pointer is on")
        #expect(news { tree, window, _ in tree.add(ScreenTree.Node("AXButton", title: "Downloads"), to: window) })
        #expect(news { tree, _, page in tree.add(ScreenTree.Node("AXStaticText", value: "2"), to: page) })
    }

    @Test func whatStandsInAFieldIsNoNews() {
        func page(field: String, letters: String? = nil, said: [String] = []) -> Sights {
            var tree = ScreenTree()
            let page = tree.add(ScreenTree.Node("AXWebArea"), to: tree.add(ScreenTree.Node("AXWindow"))), box = tree.add(ScreenTree.Node("AXTextArea", description: "Message", value: field), to: page)
            if let letters { tree.add(ScreenTree.Node("AXStaticText", value: letters), to: box) }
            for line in said { tree.add(ScreenTree.Node("AXStaticText", value: line), to: page) }
            return Sights(tree, isBrowser: true)
        }
        #expect(!page(field: "on my way", letters: "on my way").isNews(since: page(field: "")), "She typed it")
        #expect(!page(field: "").isNews(since: page(field: "on my way")))
        #expect(page(field: "", said: ["on my way"]).isNews(since: page(field: "on my way")), "It went, and stands in the chat")
        #expect(page(field: "").isNews(since: page(field: "", said: ["Deleted for you"])), "A line went away")
    }

    @Test func onlyTheBrowsersOwnBoxIsItsAddressBar() {
        func aim(isBrowser: Bool, _ target: ActionContext.Target?, focus: ActionContext.Target? = nil) -> Computer.Aim {
            let app = App(pid: 1, name: "Any", bundle: "any", isBrowser: isBrowser, engine: nil)
            var context = ActionContext(.ai, said: "go to example.com", app: app.name, isBrowser: isBrowser, window: "", page: nil, tree: ScreenTree())
            (context.target, context.focus) = (target, focus)
            return Computer.Aim(action: .type(control: nil, text: "example.com"), app: app, context: context)
        }
        let bar = ActionContext.Target("text field", "Address", isWeb: false), box = ActionContext.Target("text field", "Name", isWeb: true)
        #expect(aim(isBrowser: true, nil, focus: bar).isInAddressBar)
        #expect(aim(isBrowser: true, bar, focus: box).isInAddressBar)
        #expect(!aim(isBrowser: true, box, focus: bar).isInAddressBar)
        #expect(!aim(isBrowser: false, bar).isInAddressBar)
        #expect(!aim(isBrowser: true, ActionContext.Target("button", "Reload", isWeb: false)).isInAddressBar)
        #expect(!aim(isBrowser: true, nil).isInAddressBar)
        #expect(!aim(isBrowser: true, ActionContext.Target("text field", "Find in page", isWeb: false)).isInAddressBar)
    }

    @Test func anAppCountsAsClosedOnlyWhenItsProcessIsGone() throws {
        let process = Process()
        (process.executableURL, process.arguments) = (URL(filePath: "/bin/sleep"), ["60"])
        try process.run()
        #expect(NSRunningApplication(processIdentifier: process.processIdentifier) == nil, "macOS doesn't list it")
        #expect(Computer.isRunning(process.processIdentifier))
        process.terminate()
        process.waitUntilExit()
        #expect(!Computer.isRunning(process.processIdentifier))
        #expect(Computer.isRunning(1), "Another user's process")
    }

    @Test func aProgramGoesByTheNameItWasStartedWith() async throws {
        let folder = URL.temporaryDirectory.appending(path: "samantha-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = folder.appending(path: "grok")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(filePath: "/bin/sleep"))
        let script = folder.appending(path: "codex.py")
        try "import time; time.sleep(3600)".write(to: script, atomically: true, encoding: .utf8)
        for (program, arguments, name) in [(link, ["3600"], "grok"), (URL(filePath: "/usr/bin/env"), ["python3", script.path], "codex")] {
            let process = Process()
            (process.executableURL, process.arguments) = (program, arguments)
            try process.run()
            defer { process.terminate() }
            var seen: String?
            for _ in 0..<600 where seen != name {
                try await Task.sleep(for: .milliseconds(30))
                seen = Terminals.startedAs(process.processIdentifier)
            }
            #expect(seen == name)
        }
    }

    @Test func findsTheTabByItsTitle() {
        #expect(Terminals.names("grok", in: "samantha-app — grok — 80×24"))
        #expect(Terminals.names("claude", in: "✳ Claude Code"))
        #expect(!Terminals.names("grok", in: "grokking — zsh"))
    }

    @Test func aFolderCantPassForAProgram() {
        typealias Tab = Terminals.Tab
        let title = "claude — -zsh — 80×24"
        #expect(Terminals.program(titled: title, of: [Tab(program: "zsh", folder: "claude"), Tab(program: "claude", folder: "site")]) == "")
        #expect(Terminals.program(titled: "claude — 80×24", of: [Tab(program: "zsh", folder: "claude"), Tab(program: "claude", folder: "site")]) == "")
        #expect(Terminals.program(titled: "site — claude — 80×24", of: [Tab(program: "zsh", folder: "home"), Tab(program: "claude", folder: "site")]) == "claude")
        #expect(Terminals.program(titled: "anything", of: [Tab(program: "grok", folder: "site")]) == "grok")
    }

    @Test func knowsTheFolderAProgramIsIn() {
        #expect(Terminals.folder(of: getpid()) == URL(filePath: FileManager.default.currentDirectoryPath).resolvingSymlinksInPath().lastPathComponent)
    }

    @Test func partsOfAPasswordManagerAreHiddenToo() {
        #expect(ScreenCapture.belongs("com.apple.Passwords.MenuBarExtra", to: "com.apple.Passwords") && ScreenCapture.belongs("com.apple.Passwords", to: "com.apple.Passwords"))
        #expect(!ScreenCapture.belongs("com.apple.PasswordsFan", to: "com.apple.Passwords"))
    }

    @Test @MainActor func knowsTheKeysOfThisKeyboard() throws {
        guard let keyboard = Keyboard.current() else { return }
        #expect(keyboard.key(KeyCombo("cmd+return")!)?.flags == .maskCommand)
        for key in ["a", "c", "v", "z", "1"] { #expect(keyboard.key(KeyCombo([.cmd], key)) != nil, "\(key)") }
        let copy = try #require(keyboard.key(KeyCombo("cmd+c")!)), redo = try #require(keyboard.key(KeyCombo("cmd+shift+z")!))
        #expect(copy.flags == .maskCommand && redo.flags == [.maskCommand, .maskShift])
        #expect(keyboard.key(KeyCombo([], "☃")) == nil)
    }

    @Test(arguments: [("US", 12), ("French", 0), ("Belgian", 0), ("ABC-AZERTY", 0), ("Dvorak", 7), ("DVORAK-QWERTYCMD", 12), ("German", 12)])
    @MainActor func findsTheLockShortcutOnOtherKeyboards(_ name: String, _ code: Int) throws {
        let wanted = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(name)"] as CFDictionary
        let sources = TISCreateInputSourceList(wanted, true)?.takeRetainedValue() as? [TISInputSource]
        let property = try #require(TISGetInputSourceProperty(try #require(sources?.first), kTISPropertyUnicodeKeyLayoutData))
        let keyboard = Keyboard(layout: Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data)
        let lock = try #require(keyboard.key(ScreenLock.shortcut))
        #expect(Int(lock.code) == code && lock.flags == [.maskControl, .maskCommand])
    }

    @Test func comparesTextTheWayAppsChangeIt() {
        #expect(Computer.holds("│ > Fix the   failing\n│ test – it’s red │", "Fix the failing test - it's red", since: ""))
        #expect(!Computer.holds("Fix the", "Fix the failing test", since: ""))
        #expect(!Computer.holds(nil, "Hello", since: ""))
        #expect(!Computer.holds("Hello", "Hello", since: "Hello"), "It was there before")
        #expect(Computer.holds("🎉", "🎉", since: "") && !Computer.holds("", "🎉", since: ""))
    }

    @Test func typingIntoSomethingThatIsntABoxFailsWithoutPressingIt() {
        var c = ActionContext(.ai, said: "Write hi in the note", app: "Notes")
        c.target = .init("button", "Close")
        #expect(throws: Problem("#7 “Close” isn't a box to type in, so I typed nothing. Press it first if it opens one.")) { try Computer.mayType(into: c, number: 7) }
        c.target = .init("text area", "Note")
        #expect(throws: Never.self) { try Computer.mayType(into: c, number: 7) }
        (c.target, c.terminalProgram) = (.init("group", ""), "zsh")
        #expect(throws: Never.self) { try Computer.mayType(into: c, number: 7) }
    }

    @Test func seesWhenAFieldIsEmpty() {
        let field = ScreenTree.Node("AXTextArea", description: "Reply to Claude", placeholder: "How can I help you today?")
        #expect(Computer.isEmpty("How can I help you today?", field) && Computer.isEmpty(" \n\u{FEFF}", field) && Computer.isEmpty("Reply to Claude", field))
        #expect(!Computer.isEmpty("Dear Amy", field))
    }

    @Test func aCommandGivesBackWhatItPrinted() async throws {
        #expect(try await Shell.run("echo hello; echo there >&2") == "hello\nthere")
        #expect(try await Shell.run("pwd") == NSHomeDirectory())
        #expect(try await Shell.run("true") == "It printed nothing.")
        #expect(try await Shell.run("echo no; exit 3") == "It failed with code 3.\nno")
        let long = try await Shell.run("seq 1 20000")
        #expect(long.count <= 4_001 && long.hasSuffix("19999\n20000"))
    }

    @Test func aCommandCanBeStopped() async throws {
        var start = ContinuousClock.now
        await #expect(throws: Problem.self) { try await Shell.run("echo begun; sleep 3600", within: .milliseconds(300)) }
        #expect(.now - start < .seconds(3_000), "The time limit ends it before its hour")
        let task = Task { try await Shell.run("sleep 3600 & sleep 3600") }
        try await Task.sleep(for: .milliseconds(300))
        start = .now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(.now - start < .seconds(3_000), "Stopping it ends both sleeps")
        start = .now
        #expect(try await Shell.run("sleep 3600 & echo done") == "done")
        #expect(.now - start < .seconds(3_000), "A job left in the background isn't waited for")
    }
}

@Test(arguments: [(CGRect(x: 0, y: 0, width: 1_512, height: 982), 2.0), (CGRect(x: -2_560, y: -300, width: 2_560, height: 1_440), 1.0)])
func theRingInADevicesPictureGoesAroundTheControl(area: CGRect, scale: CGFloat) throws {
    let map = ScreenMap(area: area, scale: scale, longEdge: 1_280), control = CGRect(x: area.minX + 600, y: area.minY + 400, width: 80, height: 24)
    let accent = CGColor(srgbRed: 0.8, green: 0.1, blue: 0.2, alpha: 1), space = CGColorSpace(name: CGColorSpace.sRGB)!
    func canvas() throws -> CGContext {
        try #require(CGContext(data: nil, width: map.width, height: map.height, bitsPerComponent: 8, bytesPerRow: map.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    }
    let blank = try canvas()
    blank.setFillColor(gray: 0.5, alpha: 1)
    blank.fill(CGRect(x: 0, y: 0, width: map.width, height: map.height))
    let ringed = try ScreenCapture.ringed(try #require(blank.makeImage()), around: control, on: map, in: accent), read = try canvas()
    read.draw(ringed, in: CGRect(x: 0, y: 0, width: map.width, height: map.height))
    let bytes = try #require(read.data).assumingMemoryBound(to: UInt8.self)
    func color(_ x: CGFloat, _ y: CGFloat) -> [Int] { (0..<3).map { Int(bytes[(Int(y) * map.width + Int(x)) * 4 + $0]) } }
    func isNear(_ color: [Int], _ wanted: [Int]) -> Bool { zip(color, wanted).allSatisfy { abs($0 - $1) <= 12 } }
    let box = map.pixels(control), line = ScreenCapture.ringLine(around: control, on: map)
    for (x, y) in [(box.midX, line.minY), (box.midX, line.maxY), (line.minX, box.midY), (line.maxX, box.midY)] { #expect(isNear(color(x, y), [204, 26, 51])) }
    #expect(isNear(color(box.midX, line.minY - 4), [255, 255, 255]))
    for x in [box.minX + 1, box.midX, box.maxX - 1] { for y in [box.minY + 1, box.midY, box.maxY - 1] { #expect(isNear(color(x, y), [128, 128, 128])) } }
    #expect(isNear(color(line.minX - 12, box.midY), [128, 128, 128]) && isNear(color(box.midX, CGFloat(map.height) - line.minY), [128, 128, 128]))
}
