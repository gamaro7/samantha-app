import AppKit
import CoreGraphics
import Foundation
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

@Suite struct ControlTests {
    @MainActor @Test func herOwnWindowsAreReadOnTheMainThread() async {
        NSApplication.shared.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 40, height: 40), styleMask: .borderless, backing: .buffered, defer: false)
        (window.isReleasedWhenClosed, window.animationBehavior, window.contentView) = (false, .none, ReadAloud())
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        await Task.detached { _ = AXElement.app(getpid()).descendants(limit: 50, within: .seconds(2)).map(\.role) }.value
        #expect(!ReadAloud.onMain.isEmpty && ReadAloud.onMain.allSatisfy(\.self))
    }


    @Test func theAIDoesNothingInAnAppSheNeverLooksAt() {
        let anywhere: [Action] = [.open("Notes"), .wait(milliseconds: 500), .window(app: "1Password", .left)]
        let nowhere: [Action] = [
            .key(KeyCombo([.cmd], "c")), .copy, .paste, .menu(["Edit", "Copy"]), .type(control: nil, text: "x"), .write(app: "1Password", text: "x", send: false),
            .press(control: 1), .click(x: 1, y: 1, .left), .scroll(control: nil, .down, pixels: 100), .drag(fromX: 1, fromY: 1, toX: 2, toY: 2), .hover(control: 1),
            .select(control: 1, option: "x"), .read(control: 1), .run("ls"),
        ]
        for action in anywhere + nowhere {
            #expect(Computer.mayAct(action, from: .ai, inHiddenApp: true) == anywhere.contains(action))
            #expect(Computer.mayAct(action, from: .ai, inHiddenApp: false))
            #expect(Computer.mayAct(action, from: .user, inHiddenApp: true))
        }
    }

    @Test func aYesStandsWhileOnlyLiveTextAroundItChanges() {
        let app = App(pid: 1, name: "Brave Browser", bundle: "com.brave.Browser", isBrowser: true, isChromium: true, isElectron: false)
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

    @Test func aProgramGoesByTheNameItWasStartedWith() async throws {
        let folder = URL.temporaryDirectory.appending(path: "samantha-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = folder.appending(path: "grok")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(filePath: "/bin/sleep"))
        let script = folder.appending(path: "codex.py")
        try "import time; time.sleep(30)".write(to: script, atomically: true, encoding: .utf8)
        for (program, arguments, name) in [(link, ["30"], "grok"), (URL(filePath: "/usr/bin/env"), ["python3", script.path], "codex")] {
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

    @Test func comparesTextTheWayAppsChangeIt() {
        #expect(Computer.holds("│ > Fix the   failing\n│ test – it’s red │", "Fix the failing test - it's red", since: ""))
        #expect(!Computer.holds("Fix the", "Fix the failing test", since: ""))
        #expect(!Computer.holds(nil, "Hello", since: ""))
        #expect(!Computer.holds("Hello", "Hello", since: "Hello"), "It was there before")
        #expect(Computer.holds("🎉", "🎉", since: "") && !Computer.holds("", "🎉", since: ""))
    }

    @Test func seesWhenAFieldIsEmpty() {
        let field = ScreenTree.Node("AXTextArea", description: "Reply to Claude", placeholder: "How can I help you today?")
        #expect(Computer.isEmpty("How can I help you today?", field) && Computer.isEmpty(" \n\u{FEFF}", field) && Computer.isEmpty("Reply to Claude", field))
        #expect(!Computer.isEmpty("Dear Ana", field))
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
        await #expect(throws: Problem.self) { try await Shell.run("echo begun; sleep 30", within: .milliseconds(300)) }
        #expect(.now - start < .seconds(20), "The time limit ends it before its 30 s")
        let task = Task { try await Shell.run("sleep 30 & sleep 30") }
        try await Task.sleep(for: .milliseconds(300))
        start = .now
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(.now - start < .seconds(20), "Stopping it ends both sleeps")
        start = .now
        #expect(try await Shell.run("sleep 30 & echo done") == "done")
        #expect(.now - start < .seconds(20), "A job left in the background isn't waited for")
    }
}
