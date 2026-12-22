import AppKit
import SamanthaApp
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaRemote

enum RemoteAppBench {
    private static let identifier = "app.samantha.bench", signer = "Samantha Local Signing"
    private static let locked = 60
    private static let question = "What is the capital of Japan?", answer = "Tokyo"

    static func run(_ built: URL, folder: URL, password: String? = nil, shots: String) async throws {
        guard let repository = Bundle(url: built)?.object(forInfoDictionaryKey: "SamanthaRepository") as? String, let slash = repository.firstIndex(of: "/") else { throw BenchError("build the app first, with make app") }
        let host = "\(repository[..<slash].lowercased()).github.io", page = "https://\(host)/\(repository[slash...].dropFirst())/remote/"
        let home = folder.appending(path: "home"), data = home.appending(path: "Library/Application Support/Samantha"), sealer = Sealer(folder: data)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: data.appending(path: "Models"), withDestinationURL: Samantha.folder.appending(path: "Models"))
        let voice = folder.appending(path: "question.wav")
        _ = shell("/usr/bin/say", ["-o", voice.path, "--data-format=LEI16@48000", "\(question) [[slnc 8000]]"])

        let phone = try await pair(built, page: page, host: host, sealer: sealer, folder: folder, voice: voice, phones: data.appending(path: "Devices.json"))
        defer { phone.stop() }

        guard let settings = Bundle.main.bundleIdentifier == identifier ? .standard : UserDefaults(suiteName: identifier) else { throw BenchError("no settings for \(identifier)") }
        defer { settings.removePersistentDomain(forName: identifier) }
        settings.set(Data(#"{"isRemoteOn":true,"wakesByName":false,"hasChimes":false,"rules":{"neverSeen":["com.apple.Safari"]}}"#.utf8), forKey: "preferences")
        for key in ["isSetUp", "greeted"] { settings.set(true, forKey: key) }
        if let password {
            try useAI(in: settings, folder: data)
            try await MacPassword(sealer: sealer, file: data.appending(path: "MacPassword")).save(password)
        }
        let trial = try copy(of: built)
        defer { endAll(in: trial) }
        var app = try await launch(trial, home: home), pid = app.processIdentifier

        try await signIn(phone)
        try await timed("ready, after the page said she wasn't") {
            try await phone.when("document.getElementById('words').disabled && document.getElementById('said').textContent.includes('getting ready')", seconds: 5)
            try await phone.shoot("app-waiting", to: shots)
            try await ready(phone)
        }
        report("remote app: she keeps the Mac from sleeping by itself", isKeptAwake(by: pid), "")
        try await phone.click("#gear")
        var rows: [String] = []
        for pane in ["General", "AI", "Voice", "Control", "Privacy", "Profiles", "Remote"] {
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
        try await timed("signs out, with the reason on the page") {
            try await phone.click("#out")
            try await phone.when("document.body.innerText.includes('You signed out.')", seconds: 5)
        }
        try await signIn(phone)
        try await changeSettings(phone, shots: shots)
        report("remote app: nothing asked", !ScreenLock.isLocked && CoverBench.coverWindows(of: pid) == 0, "no cover, and the Mac stays unlocked")
        guard password != nil else {
            try await quit(app, phone)
            app = try await launch(trial, home: home)
            try await signIn(phone)
            try await turnOff(phone)
            report("remote app: she keeps the Mac awake with Remote off too", isKeptAwake(by: app.processIdentifier), "")
            return
        }

        try await timed("a typed question answered") { try await ask(phone) }
        report("remote app: covered from the first request", CoverBench.coverWindows(of: pid) > 0, "\(CoverBench.coverWindows(of: pid)) windows")
        try await phone.shoot("app-asked", to: shots)
        report("remote app: her voice plays on the device", try await phone.evaluate("({n: window.starts})")["n"] as? Int ?? 0 > 0, "")
        try await restartVoice(phone, of: trial)
        try await timed("a question spoken on the device is heard and answered") {
            let before = try await answers(phone)
            try await phone.click("#mic")
            try await Task.sleep(for: .seconds(4))
            try await phone.click("#mic")
            try await phone.when("[...document.querySelectorAll('.chat .you')].filter(p => p.textContent.includes('Japan')).length > 1 && [...document.querySelectorAll('.chat .her')].filter(p => p.textContent.includes('\(answer)')).length > \(before)", seconds: 60)
        }
        try await phone.shoot("app-talked", to: shots)
        try await leave(phone, pid)
        _ = shell("/usr/bin/pmset", ["displaysleepnow"])
        try await Task.sleep(for: .seconds(locked))
        report("remote app: locked for \(locked) s with the display asleep", ScreenLock.isLocked && isKeptAwake(by: pid), "still kept from sleeping")
        try await signIn(phone)
        try await timed("unlocked from the device, under the cover") {
            try await phone.when("document.querySelector('#locked #unlock')")
            try await phone.shoot("app-locked", to: shots)
            try await phone.click("#unlock")
            try await phone.when("!document.getElementById('locked')", seconds: 60)
            guard !ScreenLock.isLocked, CoverBench.coverWindows(of: pid) > 0 else { throw BenchError("the Mac isn't unlocked under the cover") }
        }
        try await quit(app, phone)
        report("remote app: quit under the cover", ScreenLock.isLocked && CoverBench.coverWindows(of: pid) == 0, ScreenLock.isLocked ? "the Mac is locked" : "the Mac is NOT locked")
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
        try await phone.click("[data-pane=Profiles]")
        try await timed("what Jarvis calls you saved from the device") {
            try await phone.click("[data-edit=Jarvis]")
            _ = try await phone.evaluate("(() => { document.querySelector('[data-field=\"Calls you\"]').value = 'Tony, the “boss”'; document.getElementById('save').click(); return {} })()")
            try await phone.when("(() => { document.getElementById('back2')?.click(); document.querySelector('[data-edit=Jarvis]')?.click(); return document.querySelector('[data-field=\"Calls you\"]')?.value === 'Tony, the “boss”' })()", seconds: 5)
        }
        for _ in 1...3 { try await phone.click("#back") }
    }

    private static func pair(_ built: URL, page: String, host: String, sealer: Sealer, folder: URL, voice: URL, phones: URL) async throws -> ChromePhone {
        let scripts = try ["link", "remote-helper"].map { try String(contentsOf: built.appending(path: "Contents/Resources/Remote/\($0).js"), encoding: .utf8) }
        let helper = try HelperProcess(built.appending(path: "Contents/MacOS/samantha-remote"), echo: false)
        defer { helper.stop() }
        var visits = Visits(signIn: SignIn(origin: "https://\(host)", site: host), version: "1.6.0", mac: "Test Mac")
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

    private static func quit(_ app: NSRunningApplication, _ phone: ChromePhone) async throws {
        try await timed("she is quit during the visit, with the reason on the page") {
            app.terminate()
            try await phone.when("document.body.innerText.includes('was closed on your Mac.')", seconds: 5)
        }
        let isOpen = { kill(app.processIdentifier, 0) == 0 }
        for _ in 0..<300 where isOpen() { try await Task.sleep(for: .milliseconds(100)) }
        guard !isOpen() else { throw BenchError("Samantha didn't quit") }
    }

    private static func restartVoice(_ phone: ChromePhone, of trial: URL) async throws {
        try await timed("her voice program killed, and she speaks again") {
            for pid in shell("/usr/bin/pgrep", ["-f", "\(trial.lastPathComponent)/Contents/MacOS/samantha-voice"]).split(separator: "\n").compactMap({ Int32($0) }) { kill(pid, SIGKILL) }
            _ = try await phone.evaluate("(() => { window.starts = 0; return {} })()")
            try await ask(phone)
            try await phone.when("window.starts > 0", seconds: 90)
        }
    }

    private static func leave(_ phone: ChromePhone, _ pid: pid_t) async throws {
        try await timed("the Mac locks when the visit ends, then the cover goes") {
            try await phone.click("#out")
            for _ in 0..<300 where !ScreenLock.isLocked || CoverBench.coverWindows(of: pid) > 0 { try await Task.sleep(for: .milliseconds(100)) }
            guard ScreenLock.isLocked, CoverBench.coverWindows(of: pid) == 0 else { throw BenchError("locked \(ScreenLock.isLocked), \(CoverBench.coverWindows(of: pid)) cover windows") }
        }
    }

    private static func useAI(in settings: UserDefaults, folder: URL) throws {
        guard let saved = UserDefaults(suiteName: Samantha.identifier)?.data(forKey: "connection") else { throw BenchError("Connect an AI in Samantha first") }
        let connection = try JSONDecoder().decode(Connection.self, from: saved)
        settings.set(saved, forKey: "connection")
        if connection.provider != .local { try SavedKeys(settings: settings, folder: folder).save(try Connections.savedKey(connection.provider), for: connection) }
    }

    private static func copy(of built: URL) throws -> URL {
        let copy = built.deletingLastPathComponent().appending(path: "SamanthaTrial.app")
        if FileManager.default.fileExists(atPath: copy.path) { try FileManager.default.removeItem(at: copy) }
        try FileManager.default.copyItem(at: built, to: copy)
        _ = shell("/usr/bin/plutil", ["-replace", "CFBundleIdentifier", "-string", identifier, copy.appending(path: "Contents/Info.plist").path])
        _ = shell("/usr/bin/codesign", ["--force", "--preserve-metadata=entitlements,flags,runtime", "--sign", signer, copy.path])
        return copy
    }

    private static func launch(_ app: URL, home: URL) async throws -> NSRunningApplication {
        let how = NSWorkspace.OpenConfiguration()
        (how.environment, how.createsNewApplicationInstance, how.activates, how.addsToRecentItems) = (["CFFIXED_USER_HOME": home.path], true, false, false)
        return try await NSWorkspace.shared.openApplication(at: app, configuration: how)
    }
}
