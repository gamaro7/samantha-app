import CoreGraphics
import Foundation
import Testing

@testable import SamanthaControl
@testable import SamanthaCore

/// Only what needs no permission. The rest runs in `FixtureApp`, from the signed test app.
@Suite struct ControlTests {
    @Test func aProgramGoesByTheNameItWasStartedWith() async throws {
        let folder = URL.temporaryDirectory.appending(path: "samantha-\(UUID())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let link = folder.appending(path: "grok")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(filePath: "/bin/sleep"))
        let script = folder.appending(path: "codex.py")
        try "import time; time.sleep(5)".write(to: script, atomically: true, encoding: .utf8)
        for (program, arguments, name) in [(link, ["5"], "grok"), (URL(filePath: "/usr/bin/env"), ["python3", script.path], "codex")] {
            let process = Process()
            (process.executableURL, process.arguments) = (program, arguments)
            try process.run()
            defer { process.terminate() }
            // `env` needs a moment to become Python, and Python to become the real Python.
            var seen: String?
            for _ in 0..<100 where seen != name {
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
        // The same without the name of the shell.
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
        // A Mac without a screen, such as the one that runs these tests on GitHub, may have no layout.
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
        let start = ContinuousClock.now
        await #expect(throws: Problem.self) { try await Shell.run("echo begun; sleep 30", within: .milliseconds(300)) }
        let task = Task { try await Shell.run("sleep 30 & sleep 30") }
        try await Task.sleep(for: .milliseconds(300))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(.now - start < .seconds(5))
        // What it left running in the background doesn't hold her up.
        #expect(try await Shell.run("sleep 2 & echo done") == "done")
        #expect(.now - start < .seconds(5))
    }
}
