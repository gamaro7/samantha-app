import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SamanthaRemote

@MainActor
enum UnlockBench {
    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        try EndToEnd.needSamanthaQuit()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        let runs = options.int("runs", 5), asleep = options.int("asleep", 2)
        let folder = URL.temporaryDirectory.appending(path: "samantha-unlock-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let password = MacPassword(sealer: Sealer(folder: folder), file: folder.appending(path: "MacPassword"))
        let app = options.string("app", "")
        guard let typed = askForPassword(minutes: app.isEmpty ? 1 : 6) else { throw BenchError("No password was given, so nothing was locked") }
        try await password.save(typed)
        try await rounds(runs, asleep: asleep, password)
        guard !app.isEmpty else { return }
        defer { endAll(in: folder) }
        do {
            try await RemoteAppBench.run(URL(fileURLWithPath: app), folder: folder.appending(path: "app"), password: typed, shots: options.string("shots", ""))
        } catch { report("remote app", false, "\(error)") }
        guard ScreenLock.isLocked, options.string("stay", "") != "locked" else { return }
        let outcome = await Computer().unlock(typed, isCheckedByFaceID: true)
        report("unlocked again at the end", !ScreenLock.isLocked, "\(outcome)")
    }

    private static func rounds(_ runs: Int, asleep: Int, _ password: MacPassword) async throws {
        let cover = Cover(), monitor = InputMonitor { _ in }, computer = Computer()
        defer {
            monitor.isCovered = false
            cover.lower()
        }
        try cover.raise(.animation, accent: "#FF7F6B")
        monitor.isCovered = true
        guard monitor.isHolding else { throw BenchError("The keyboard and trackpad couldn't be held") }
        var failed = 0
        for round in 1...runs {
            let locking = ContinuousClock.now
            try await ScreenLock.lock()
            let locked = Int(locking.millisecondsToNow), sleeps = round > runs - asleep
            try await Task.sleep(for: .seconds(2))
            if sleeps { try await sleepDisplay() }
            let isAsleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0, start = ContinuousClock.now
            let outcome = await computer.unlock(try await password.opened(), isCheckedByFaceID: true)
            let took = Int(start.millisecondsToNow)
            var problem: String?
            if case .problem(let why) = outcome { problem = why }
            let passed = problem == nil && !ScreenLock.isLocked && isAsleep == sleeps
            if !passed { failed += 1 }
            report("unlock round \(round)", passed, "locked in \(locked) ms, display \(isAsleep ? "asleep" : "awake"), " + (problem ?? "unlocked \(took) ms after the phone's answer"))
            guard problem == nil else { break }
            try await Task.sleep(for: .seconds(2))
        }
        report("unlock: \(failed) rounds failed", failed == 0, "\(runs) rounds, \(asleep) with the display asleep")
    }

    private static func askForPassword(minutes: Int) -> String? {
        let alert = NSAlert(), field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        alert.messageText = "This test locks and unlocks this Mac"
        alert.informativeText = "Type this Mac’s password. It is checked here, sealed for this test and deleted at its end. Then leave the Mac alone for about \(minutes == 1 ? "a minute" : "\(minutes) minutes")."
        alert.accessoryView = field
        alert.addButton(withTitle: "Start")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn && !field.stringValue.isEmpty ? field.stringValue : nil
    }

    private static func sleepDisplay() async throws {
        let sleep = Process()
        (sleep.executableURL, sleep.arguments) = (URL(filePath: "/usr/bin/pmset"), ["displaysleepnow"])
        try sleep.run()
        try await Task.sleep(for: .seconds(4))
    }
}
