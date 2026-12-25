import AppKit
import SamanthaApp
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaRemote

enum RemoteAppBench {
    private static let signer = "Samantha Local Signing"
    private static let locked = 60
    private static let question = "What is the capital of Japan?", answer = "Tokyo"

    static func run(_ built: URL, folder: URL, password: String? = nil, shots: String) async throws {
        let bundle = Bundle(url: built)
        guard let page = bundle?.object(forInfoDictionaryKey: "SamanthaPage") as? String, let host = URL(string: page)?.host(),
              let version = bundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else { throw BenchError("build the app first, with make app") }
        let own = try TrialHome(in: folder), data = own.data, sealer = Sealer(folder: data)
        let voice = folder.appending(path: "question.wav")
        _ = shell("/usr/bin/say", ["-o", voice.path, "--data-format=LEI16@48000", "\(question) [[slnc 8000]]"])

        let phone = try await pair(built, version: version, page: page, host: host, sealer: sealer, folder: folder, voice: voice, phones: data.appending(path: "Devices.json"))
        defer { phone.stop() }

        defer { own.forgetSettings() }
        own.use(#"{"isRemoteOn":true,"wakesByName":false,"hasFace":false,"hasChimes":false,"rules":{"neverSeen":["com.apple.Safari"]}}"#)
        if let password {
            try own.useAI()
            try await MacPassword(sealer: sealer, file: data.appending(path: "MacPassword")).save(password)
        }
        let trial = try copy(of: built)
        defer { endAll(in: trial) }
        var app = try await own.launch(trial), pid = app.processIdentifier

        try await signIn(phone)
        try await timed("ready, after the page said she wasn't") {
            try await phone.when("document.getElementById('words').disabled && document.getElementById('said').textContent.includes('getting ready')", seconds: 5)
            try await phone.shoot("app-waiting", to: shots)
            try await ready(phone)
        }
        try check("she keeps the Mac from sleeping by itself", isKeptAwake(by: pid))
        try await phone.click("#gear")
        var rows: [String] = []
        for pane in ["General", "AI", "Voice", "Control", "Privacy", "Characters", "Remote"] {
            try await phone.click("[data-pane=\(pane)]")
            try await phone.when("document.querySelectorAll('#layer .group > *').length > 0")
            try await phone.shoot("app-\(pane.lowercased())", to: shots)
            rows.append("\(pane) \(try await phone.evaluate("({n: document.querySelectorAll('#layer .group > *').length})")["n"] as? Int ?? 0)")
            if pane == "Remote" { try await phone.when("document.querySelectorAll('[data-forget]').length === 1 && document.getElementById('layer').textContent.includes('This device, connected now')") }
            try await phone.click("#back")
        }
        try await phone.click("#back")
        report("remote app: her settings and this device show", true, rows.joined(separator: ", "))

        try await timed("her screen shows") {
            try await phone.click("#screen")
            try await phone.when("document.querySelector('#chat img.shot')?.naturalWidth > 0")
        }
        try await phone.shoot("app-screen-wide", to: shots, isWide: true)
        try await phone.shoot("app-screen", to: shots)
        try await keepsUp(phone, pid)
        try await timed("signs out, with the reason on the page") {
            try await phone.click("#out")
            try await phone.when("document.body.innerText.includes('You signed out.')", seconds: 5)
        }
        try await signIn(phone)
        try await changeSettings(phone, shots: shots)
        try check("nothing asked", !ScreenLock.isLocked && CoverBench.coverWindows(of: pid) == 0, "no cover, and the Mac stays unlocked")
        guard password != nil else {
            guard let helper = programs("samantha-remote", of: trial).first.flatMap(NSRunningApplication.init(processIdentifier:)) else { throw BenchError("Remote's helper isn't running") }
            try await quit(app, phone, asking: helper)
            app = try await own.launch(trial)
            try await signIn(phone)
            try await turnOff(phone)
            try check("she keeps the Mac awake with Remote off too", isKeptAwake(by: app.processIdentifier))
            return
        }

        try await timed("a typed question answered") { try await ask(phone) }
        try check("covered from the first request", CoverBench.coverWindows(of: pid) > 0, "\(CoverBench.coverWindows(of: pid)) windows")
        try await phone.shoot("app-asked", to: shots)
        try check("her voice plays on the device", await phone.evaluate("({n: window.starts})")["n"] as? Int ?? 0 > 0)
        try await restartVoice(phone, of: trial)
        try await timed("a question spoken on the device is heard and answered") {
            let before = try await answers(phone)
            try await phone.click("#mic")
            try await Task.sleep(for: .seconds(4))
            try await phone.click("#mic")
            try await phone.when("[...document.querySelectorAll('.chat .you')].filter(p => p.textContent.includes('Japan')).length > 1 && [...document.querySelectorAll('.chat .her')].filter(p => p.textContent.includes('\(answer)')).length > \(before)", seconds: 60)
        }
        try await phone.shoot("app-talked", to: shots)
        try await timed("a key pressed at the Mac locks it, and the page says so") {
            await CoverBench.key(11, isHers: false)
            try await locks(pid)
            try await phone.when("document.getElementById('gate').innerText.includes('Someone touched this Mac, so it locked.')")
        }
        try await unlock(phone, pid, shots: shots)
        try await timed("a question answered after the touch") { try await ask(phone) }
        try await leave(phone, pid)
        _ = shell("/usr/bin/pmset", ["displaysleepnow"])
        try await Task.sleep(for: .seconds(locked))
        try check("locked for \(locked) s with the display asleep", ScreenLock.isLocked && isKeptAwake(by: pid), "still kept from sleeping")
        try await signIn(phone)
        try await unlock(phone, pid, shots: shots)
        try await quit(app, phone, asking: app)
        try check("quit under the cover", ScreenLock.isLocked && CoverBench.coverWindows(of: pid) == 0, ScreenLock.isLocked ? "the Mac is locked" : "the Mac is NOT locked")
    }

    @MainActor
    private static func keepsUp(_ phone: ChromePhone, _ pid: pid_t) async throws {
        _ = try await phone.evaluate("""
            (() => { window.pictures = 0
              new MutationObserver(changes => changes.forEach(change => change.addedNodes.forEach(node => { if (node.className === 'shot') window.pictures++ }))).observe(document.getElementById('chat'), {childList: true})
              return {} })()
            """)
        NSApplication.shared.setActivationPolicy(.accessory)
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 400, height: 300), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 2)
        defer { window.close() }
        func pictures(_ change: (Int) -> Void) async throws -> (count: Int, cpu: Double) {
            let before = try await phone.evaluate("({count: window.pictures})")["count"] as? Int ?? 0, start = RemoteBench.cpuSeconds([pid])
            for half in 0..<16 {
                change(half)
                try await Task.sleep(for: .milliseconds(500))
            }
            return ((try await phone.evaluate("({count: window.pictures})")["count"] as? Int ?? 0) - before, (RemoteBench.cpuSeconds([pid]) - start) / 8 * 100)
        }
        let still = try await pictures { _ in }
        window.orderFrontRegardless()
        let moving = try await pictures { half in
            window.backgroundColor = NSColor(hue: CGFloat(half) / 16, saturation: 1, brightness: 1, alpha: 1)
            window.display()
        }
        try await phone.click("#screen")
        try await phone.when("!document.querySelector('.shot')")
        let off = try await pictures { _ in }
        report("remote app: her screen keeps up", moving.count >= 6 && off.count == 0, String(format: "in 8 s each: %d new pictures and %.1f%% of one core with nothing of the test moving, %d and %.1f%% while a window changes twice a second, %d and %.1f%% with Screen off", still.count, still.cpu, moving.count, moving.cpu, off.count, off.cpu))
    }

    private static func changeSettings(_ phone: ChromePhone, shots: String) async throws {
        try await phone.click("#gear")
        try await phone.click("[data-pane=General]")
        for wanted in ["true", "false", "true"] {
            try await timed("Chimes turned \(wanted == "true" ? "on" : "off") in Settings on the device") {
                try await phone.click("[data-id=\"General/Chimes\"]")
                try await phone.when("document.querySelector('[data-id=\"General/Chimes\"]')?.getAttribute('aria-checked') === '\(wanted)'", seconds: 5)
            }
        }
        try await phone.click("#back")
        try await phone.click("[data-pane=Control]")
        try await timed("Safari removed from the apps she never looks at, after Face ID") {
            try await phone.click("[data-item=Safari]")
            try await phone.when("(() => { const yes = document.getElementById('yes')?.getBoundingClientRect(); return yes && document.elementFromPoint(yes.x + yes.width / 2, yes.y + yes.height / 2)?.id === 'yes' })()", seconds: 5)
            try await phone.shoot("app-question", to: shots)
            try await Task.sleep(for: .milliseconds(700))
            try await phone.click("#yes")
            try await phone.when("!document.querySelector('[data-item=Safari]')", seconds: 5)
        }
        try await phone.click("#back")
        try await phone.click("[data-pane=Characters]")
        try await timed("what Jarvis calls you saved from the device") {
            try await phone.click("[data-edit=Jarvis]")
            _ = try await phone.evaluate("(() => { document.querySelector('[data-field=\"Calls you\"]').value = 'Tony, the “boss”'; document.getElementById('save').click(); return {} })()")
            try await phone.when("(() => { document.getElementById('back2')?.click(); document.querySelector('[data-edit=Jarvis]')?.click(); return document.querySelector('[data-field=\"Calls you\"]')?.value === 'Tony, the “boss”' })()", seconds: 5)
        }
        for _ in 1...3 { try await phone.click("#back") }
    }

    private static func pair(_ built: URL, version: String, page: String, host: String, sealer: Sealer, folder: URL, voice: URL, phones: URL) async throws -> ChromePhone {
        let scripts = try ["link", "remote-helper"].map { try String(contentsOf: built.appending(path: "Contents/Resources/Remote/\($0).js"), encoding: .utf8) }
        let helper = try HelperProcess(built.appending(path: "Contents/MacOS/samantha-remote"), echo: false)
        defer { helper.stop() }
        var visits = Visits(signIn: SignIn(origin: "https://\(host)", site: host), version: version, mac: "Test Mac")
        func apply(_ effects: [Visits.Effect]) { effects.compactMap { visits.command(for: $0, sealer: sealer) }.forEach(helper.send) }
        try await helper.next { $0.ready == true }
        helper.send(.init(load: scripts.joined(separator: "\n")))
        let secret = visits.invite()
        apply([.rooms])
        _ = try await helper.services(atLeast: 1, seconds: 15)
        let phone = try await ChromePhone(page: nil, address: "\(page)#pair=\(secret.base64URL)", folder: folder.appending(path: "phone"), microphone: voice)
        try await phone.addPasskeys()
        try await phone.when("document.getElementById('make')")
        _ = try await phone.evaluate("(() => { window.starts = 0; const start = AudioBufferSourceNode.prototype.start; AudioBufferSourceNode.prototype.start = function (...all) { window.starts++; return start.apply(this, all) }; document.getElementById('make').click(); return {} })()")
        while visits.signIn.pending == nil { apply(visits.received(try await helper.next { _ in true })) }
        apply(visits.pair(sealer: sealer))
        try await phone.when("document.getElementById('go')")
        try visits.signIn.save(to: phones)
        report("remote app: paired on the published page", true, page)
        return phone
    }

    private static func check(_ what: String, _ isTrue: Bool, _ detail: String = "") throws {
        guard report("remote app: \(what)", isTrue, detail) else { throw BenchError("not as it should be: \(what)") }
    }

    private static func timed(_ what: String, _ body: () async throws -> Void) async throws {
        let start = ContinuousClock.now
        try await body()
        report("remote app: \(what)", true, ms(start.duration(to: .now)))
    }

    private static func signIn(_ phone: ChromePhone) async throws {
        try await phone.when("document.getElementById('go')")
        try await timed("signed in") {
            try await phone.click("#go")
            try await phone.when("document.getElementById('words')", seconds: 60)
        }
    }

    private static func turnOff(_ phone: ChromePhone) async throws {
        try await timed("Remote turned off from the device, with the reason on the page") {
            _ = try await phone.evaluate("(() => { window.confirm = () => true; return {} })()")
            try await phone.click("#gear")
            try await phone.click("[data-pane=Remote]")
            try await phone.click("#remote-off")
            try await phone.when("document.body.innerText.includes('Remote was turned off.')", seconds: 5)
        }
    }

    private static func isKeptAwake(by pid: pid_t) -> Bool {
        shell("/usr/bin/pmset", ["-g", "assertions"]).split(separator: "\n").contains { $0.contains("pid \(pid)(") && $0.contains("PreventUserIdleSystemSleep") }
    }

    private static func answers(_ phone: ChromePhone) async throws -> Int {
        try await phone.evaluate("({n: [...document.querySelectorAll('.chat .her')].filter(p => p.textContent.includes('\(answer)')).length})")["n"] as? Int ?? 0
    }

    private static func ready(_ phone: ChromePhone) async throws {
        try await phone.when("document.getElementById('words')?.disabled === false", seconds: 120)
    }

    private static func ask(_ phone: ChromePhone) async throws {
        _ = try await phone.evaluate("(() => { document.getElementById('chat').innerHTML = ''; document.getElementById('words').value = '\(question)'; document.getElementById('ask').requestSubmit(); return {} })()")
        try await phone.when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent.includes('\(answer)'))", seconds: 60)
    }

    private static func quit(_ app: NSRunningApplication, _ phone: ChromePhone, asking asked: NSRunningApplication) async throws {
        try await timed("she is quit during the visit, with the reason on the page") {
            asked.terminate()
            try await phone.when("document.body.innerText.includes('was closed on your Mac.')", seconds: 5)
        }
        guard await TrialHome.ended(app, within: 30) else { throw BenchError("Samantha didn't quit") }
    }

    private static func programs(_ name: String, of app: URL) -> [pid_t] {
        shell("/usr/bin/pgrep", ["-f", "\(app.lastPathComponent)/Contents/MacOS/\(name)"]).split(separator: "\n").compactMap { pid_t($0) }
    }

    private static func restartVoice(_ phone: ChromePhone, of trial: URL) async throws {
        try await timed("her voice program killed, and she speaks again") {
            for pid in programs("samantha-voice", of: trial) { kill(pid, SIGKILL) }
            _ = try await phone.evaluate("(() => { window.starts = 0; return {} })()")
            try await ask(phone)
            try await phone.when("window.starts > 0", seconds: 90)
        }
    }

    private static func leave(_ phone: ChromePhone, _ pid: pid_t) async throws {
        try await timed("the cover stays when the visit ends, and a key pressed at the Mac locks it") {
            try await phone.click("#out")
            try await phone.when("document.body.innerText.includes('You signed out.')", seconds: 5)
            try await Task.sleep(for: .seconds(5))
            guard !ScreenLock.isLocked, CoverBench.coverWindows(of: pid) > 0 else { throw BenchError("locked \(ScreenLock.isLocked), \(CoverBench.coverWindows(of: pid)) cover windows after the visit") }
            await CoverBench.key(11, isHers: false)
            try await locks(pid)
        }
    }

    private static func locks(_ pid: pid_t) async throws {
        for _ in 0..<300 where !ScreenLock.isLocked || CoverBench.coverWindows(of: pid) > 0 { try await Task.sleep(for: .milliseconds(100)) }
        guard ScreenLock.isLocked, CoverBench.coverWindows(of: pid) == 0 else { throw BenchError("locked \(ScreenLock.isLocked), \(CoverBench.coverWindows(of: pid)) cover windows") }
    }

    private static func unlock(_ phone: ChromePhone, _ pid: pid_t, shots: String) async throws {
        try await timed("unlocked from the device, under the cover") {
            try await phone.when("document.getElementById('unlock')")
            try await phone.shoot("app-locked", to: shots)
            try await phone.click("#unlock")
            try await phone.when("document.getElementById('gate').hidden", seconds: 60)
            guard !ScreenLock.isLocked, CoverBench.coverWindows(of: pid) > 0 else { throw BenchError("the Mac isn't unlocked under the cover") }
        }
    }

    private static func copy(of built: URL) throws -> URL {
        let copy = built.deletingLastPathComponent().appending(path: "SamanthaTrial.app")
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: built, to: copy)
        _ = shell("/usr/bin/plutil", ["-replace", "CFBundleIdentifier", "-string", TrialHome.identifier, copy.appending(path: "Contents/Info.plist").path])
        _ = shell("/usr/bin/codesign", ["--force", "--preserve-metadata=entitlements,flags,runtime", "--sign", signer, copy.path])
        return copy
    }
}
