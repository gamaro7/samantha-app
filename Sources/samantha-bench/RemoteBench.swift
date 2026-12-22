import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaSpeech
import SamanthaTesting

enum RemoteBench {
    static func run(_ options: Options) async throws {
        let limit = options.int("limit", 600)
        Task.detached {
            try await Task.sleep(for: .seconds(limit))
            report("remote", false, "no result in \(limit) s")
            exit(1)
        }
        let repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let link = try String(contentsOf: repo.appending(path: "docs/remote/link.js"), encoding: .utf8)
        let script = try link + "\n" + String(contentsOf: repo.appending(path: "Support/remote-helper.js"), encoding: .utf8)
        let built = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: "samantha-remote")
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-remote-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let sandbox = options.string("sandbox", "none")
        let helperFile = try sandboxed(built, as: sandbox, in: folder)
        if options.string("page", "") == "true" { return try await page(helperFile, script: script, folder: folder, repo: repo, runs: options.int("runs", 3), drops: options.int("drops", 1), shots: options.string("shots", "")) }
        var failures = 0
        for round in (0..<options.int("runs", 3)).map({ $0 + 1 }) {
            let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) })
            let helper = try HelperProcess(helperFile, echo: true)
            defer { helper.stop() }
            let started = ContinuousClock.now
            try await helper.next { $0.ready == true }
            helper.send(.init(load: script))
            helper.send(.init(listen: [.init(room: "test", key: key)]))
            try await helper.next { $0.listening == ["test"] }
            let services = try await helper.services(atLeast: 1, seconds: 15)
            let joined = started.duration(to: .now)
            let phone = try await ChromePhone(page: phonePage(link: link, key: key), address: nil, folder: folder.appending(path: "chrome-\(round)"))
            defer { phone.stop() }
            let result = try await phone.evaluate("phone.run()")
            let flood = try await phone.evaluate("phone.flood(200)")
            let after = try await phone.evaluate("phone.dialAgain()")
            try await Task.sleep(for: .seconds(1))
            helper.send(.init(status: true))
            let status = try await helper.next { $0.status != nil }.status
            let passed = result["connected"] as? Bool == true && after["connected"] as? Bool == true && result["strangerClosed"] as? Bool == true
            if !passed { failures += 1 }
            report("remote round \(round)", passed, """
                sandbox \(sandbox), \(services) of 2 services in \(ms(joined)); \
                connected in \(result["connectMs"] ?? "-") ms; 20 round trips \(result["trips"] ?? "-") ms; \
                a \(result["pictureSize"] ?? "-") byte picture in \(result["pictureMs"] ?? "-") ms; \
                a link that never signed in closed after \(result["strangerMs"] ?? "-") ms; \
                \(flood["sent"] ?? "-") offers with another key, helper refused \(status?.refused ?? -1); \
                then connected again in \(after["connectMs"] ?? "-") ms
                """)
        }
        if options.int("idle", 0) > 0 { try await idle(helperFile, script: script, seconds: options.int("idle", 0)) }
        report("remote", failures == 0, "\(failures) rounds failed")
    }

    @MainActor
    private static func page(_ helperFile: URL, script: String, folder: URL, repo: URL, runs: Int, drops: Int, shots: String) async throws {
        let port = 8_767, origin = "http://localhost:\(port)"
        let server = Process()
        server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        server.arguments = ["-m", "http.server", String(port), "--bind", "127.0.0.1", "--directory", repo.appending(path: "docs").path]
        server.standardOutput = FileHandle.nullDevice
        server.standardError = FileHandle.nullDevice
        try server.run()
        defer { end(server) }
        try await Task.sleep(for: .seconds(1))
        let voice = folder.appending(path: "voice.wav")
        _ = shell("/usr/bin/say", ["-o", voice.path, "--data-format=LEI16@48000", "Find trains to Florence on Friday, and put the cheapest one in my calendar."])
        let herFile = folder.appending(path: "her.wav"), rate = KokoroVoice.sampleRate
        _ = shell("/usr/bin/say", ["-o", herFile.path, "--data-format=LEI16@24000", "Three trains leave for Florence on Friday. The cheapest one leaves at nine. Shall I put it in your calendar?"])
        let her = try Recordings.read(herFile, rate: rate), third = her.count / 3, pieceSeconds = Double(third) / rate
        let pieces = try (0..<3).map { try Flac.encode(Array(her[($0 * third)..<(($0 + 1) * third)]), rate: rate) }, whole = try Flac.encode(her, rate: rate)
        var failures = 0
        for round in 1...runs {
            let sealer = Sealer(file: folder.appending(path: "seal-\(round)/Seal"), chip: .software)
            var visits = Visits(signIn: SignIn(origin: origin, site: "localhost"), version: "1.6.0", mac: "Test Mac")
            let helper = try HelperProcess(helperFile, echo: false)
            defer { helper.stop() }
            try await helper.next { $0.ready == true }
            helper.send(.init(load: script))
            let secret = visits.invite()
            helper.send(.init(listen: visits.rooms(sealer: sealer)))
            _ = try await helper.services(atLeast: 1, seconds: 15)
            let phone = try await ChromePhone(page: nil, address: "\(origin)/remote/#pair=\(secret.base64URL)", folder: folder.appending(path: "page-\(round)"), microphone: voice)
            defer { phone.stop() }
            _ = try await phone.command("WebAuthn.enable", [:])
            _ = try await phone.command("WebAuthn.addVirtualAuthenticator", ["options": ["protocol": "ctap2", "ctap2Version": "ctap2_1", "transport": "internal", "hasResidentKey": true, "hasUserVerification": true, "isUserVerified": true, "automaticPresenceSimulation": true, "hasPrf": true]])
            var log: [String] = [], times: [String: Duration] = [:], step = Data(repeating: 9, count: 32), answered: (yes: Bool, faceID: Bool)?, changes: [String] = [], sound: (rate: Int, samples: [Float], afterOff: Int) = (0, [], 0), isTalking = false, played: [(id: Int, at: ContinuousClock.Instant)] = [], sentAt: [Int: ContinuousClock.Instant] = [:]
            var link = "", trusts: [ContinuousClock.Instant] = [], asks: [String] = [], unlocks: [Bool] = [], left = 0, awayShown: [String] = [], backs: [Duration] = []
            let clock = ContinuousClock(), start = clock.now
            func apply(_ effects: [Visits.Effect]) {
                for effect in effects {
                    if case .trust(let trusted) = effect { (link, trusts) = (trusted, trusts + [clock.now]) }
                    if let command = visits.command(for: effect, sealer: sealer) {
                        helper.send(command)
                        continue
                    }
                    switch effect {
                    case .offered(let pending):
                        times["offered"] = start.duration(to: clock.now)
                        log.append("code \(pending.code) from \(pending.name)")
                    case .visit:
                        times["signed in"] = start.duration(to: clock.now)
                        apply(visits.tell(.init(.state, text: "Listening", name: "listening")))
                        var settings = PhoneMessage(.settings)
                        settings.settings = [
                            PhoneSetting(.general, "Chimes", note: "When she wakes, sleeps, asks or is stopped", .toggle, value: "On"),
                            PhoneSetting(.control, "Ask before", note: "Deleting, paying and passwords always ask, and need a click", .choice, value: "Risky actions", options: ["Risky actions", "Every action"]),
                            PhoneSetting(.remote, "Cover", note: "Hides every screen from the phone’s first request. A touch at the Mac locks it", .choice, value: "Her animation", options: ["Her animation", "Black"]),
                            PhoneSetting(.voice, "Microphone", .info, value: "MacBook Pro Microphone", isAtMacOnly: true),
                            PhoneSetting(.profiles, "Calls you", .text, value: "", group: "Jarvis"),
                            PhoneSetting(.profiles, "Voice", .choice, value: "George, British", options: ["George, British", "Lewis, British"], group: "Jarvis"),
                            PhoneSetting(.profiles, "Personality", .paragraph, value: "Dry wit.", group: "Jarvis"),
                            PhoneSetting(.control, "Apps she never looks at", note: "Password managers, always", .list, value: "", options: ["Safari", "Mail"], action: "Remove"),
                        ]
                        apply(visits.tell(settings) + visits.tell(visits.phones))
                    case .ask(let text):
                        asks.append(text)
                        guard asks.count == 1 else { break }
                        times["asked"] = start.duration(to: clock.now)
                        apply(visits.tell(.init(.said, text: "You said: \(text)", name: "her")))
                        step = Data(text.utf8)
                        apply(visits.ask("Delete “Budget.xlsx”?", detail: "From Documents, with its 3 versions", choices: (no: "Keep it", yes: "Delete"), about: step, faceID: true))
                    case .answer(_, let yes, let faceID):
                        times["answered"] = start.duration(to: clock.now)
                        answered = (yes, faceID)
                    case .setting(let id, let wanted):
                        times["changed"] = start.duration(to: clock.now)
                        changes.append("\(id) to \(wanted)")
                    case .talk(let on):
                        if on { times["talk"] = start.duration(to: clock.now) }
                        isTalking = on
                    case .sound(let rate, let samples):
                        if times["sound"] == nil { times["sound"] = start.duration(to: clock.now) }
                        sound.rate = rate
                        if isTalking { sound.samples += samples } else { sound.afterOff += samples.count }
                    case .played(let id):
                        played.append((id, clock.now))
                    case .left: left += 1
                    case .unlock(let isChecked): unlocks.append(isChecked)
                    case .edit(let group, let fields):
                        times["changed"] = start.duration(to: clock.now)
                        changes.append("\(group): " + fields.sorted { $0.key < $1.key }.map { "\($0.key) to \($0.value)" }.joined(separator: ", "))
                    default: break
                    }
                }
            }
            let pump = Task { @MainActor in
                while !Task.isCancelled, let event = try? await helper.next(seconds: 120, { _ in true }) {
                    apply(visits.received(event))
                }
            }
            defer { pump.cancel() }
            func when(_ test: String, seconds: Int = 30) async throws {
                for _ in 0..<(seconds * 10) {
                    if try await phone.evaluate("(() => ({ok: !!(\(test))}))()")["ok"] as? Bool == true { return }
                    try await Task.sleep(for: .milliseconds(100))
                }
                throw BenchError("the page never showed \(test): \(try await phone.evaluate("({text: document.body.innerText.slice(0, 300)})")["text"] ?? "")")
            }
            func shoot(_ name: String) async throws {
                guard !shots.isEmpty else { return }
                _ = try await phone.command("Emulation.setDeviceMetricsOverride", ["width": 390, "height": 844, "deviceScaleFactor": 2, "mobile": true])
                _ = try await phone.command("Emulation.setEmulatedMedia", ["features": [["name": "prefers-color-scheme", "value": round % 2 == 0 ? "dark" : "light"]]])
                try await Task.sleep(for: .milliseconds(500))
                let shot = try await phone.command("Page.captureScreenshot", ["format": "png"])
                if let data = (shot["data"] as? String).flatMap({ Data(base64Encoded: $0) }) { try data.write(to: URL(fileURLWithPath: shots).appending(path: "\(name)-\(round).png")) }
            }
            func click(_ selector: String) async throws {
                try await when("document.querySelector('\(selector)')")
                let box = try await phone.evaluate("(() => { const e = document.querySelector('\(selector)'); e.scrollIntoView({block: 'center'}); const r = e.getBoundingClientRect(); return {x: r.x + r.width / 2, y: r.y + r.height / 2} })()")
                for type in ["mousePressed", "mouseReleased"] {
                    _ = try await phone.command("Input.dispatchMouseEvent", ["type": type, "x": box["x"] ?? 0, "y": box["y"] ?? 0, "button": "left", "clickCount": 1])
                }
            }
            var phoneCode = ""
            do {
                try await when("document.getElementById('make')")
                _ = try await phone.evaluate("(() => { document.getElementById('make').click(); return {} })()")
                try await when("document.querySelector('.big')")
                phoneCode = try await phone.evaluate("({code: document.querySelector('.big').textContent})")["code"] as? String ?? ""
                if round == 1 {
                    try await Task.sleep(for: .seconds(Relay.signInTime + 2))
                    try await when("document.querySelector('.big')?.textContent === '\(phoneCode)'", seconds: 1)
                }
                apply(visits.pair(sealer: sealer))
                try await when("document.getElementById('go')")
                _ = try await phone.evaluate("(() => { document.getElementById('go').click(); return {} })()")
                try await when("document.getElementById('words')")
                apply(visits.askToUnlock("Samantha can unlock it and work under the cover."))
                try await when("document.querySelector('#locked #unlock')")
                try await shoot("locked")
                try await click("#unlock")
                for _ in 0..<100 where unlocks.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
                apply(visits.tell(.init(.locked, on: false)))
                try await when("!document.getElementById('locked')")
                _ = try await phone.evaluate("(() => { document.getElementById('words').value = 'Open Safari'; document.getElementById('ask').requestSubmit(); return {} })()")
                try await when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'You said: Open Safari')")
                try await when("document.getElementById('yes')?.textContent === 'Delete' && document.getElementById('no')?.textContent === 'Keep it' && document.querySelector('.card q')?.textContent === 'From Documents, with its 3 versions'")
                try await Task.sleep(for: .milliseconds(700))
                try await shoot("talk")
                _ = try await phone.evaluate("(() => { document.getElementById('yes').click(); return {} })()")
                for _ in 0..<100 where answered == nil { try await Task.sleep(for: .milliseconds(100)) }
                try await click("#gear")
                try await shoot("settings")
                try await click("[data-pane=General]")
                try await click("[data-id=\"General/Chimes\"]")
                for _ in 0..<100 where changes.count < 1 { try await Task.sleep(for: .milliseconds(100)) }
                try await click("#back")
                try await click("[data-pane=Control]")
                try await when("document.querySelector('[data-id=\"Control/Ask before\"]')")
                _ = try await phone.evaluate("(() => { const s = document.querySelector('[data-id=\"Control/Ask before\"]'); s.value = 'Every action'; s.dispatchEvent(new Event('change')); return {} })()")
                for _ in 0..<100 where changes.count < 2 { try await Task.sleep(for: .milliseconds(100)) }
                _ = try await phone.evaluate("(() => { window.confirm = () => true; document.querySelector('[data-item=Mail]').click(); return {} })()")
                for _ in 0..<100 where changes.count < 3 { try await Task.sleep(for: .milliseconds(100)) }
                try await shoot("control")
                try await click("#back")
                try await click("[data-pane=Profiles]")
                try await click("[data-edit=Jarvis]")
                try await when("document.querySelector('[data-field=\"Calls you\"]')")
                _ = try await phone.evaluate("(() => { document.querySelector('[data-field=\"Calls you\"]').value = 'Tony'; document.querySelector('[data-field=\"Voice\"]').value = 'Lewis, British'; return {} })()")
                try await shoot("profile")
                try await click("#save")
                for _ in 0..<100 where changes.count < 4 { try await Task.sleep(for: .milliseconds(100)) }
                try await click("#back")
                try await click("[data-pane=Voice]")
                try await when("document.querySelector('.layer select, .layer .sw') === null && document.querySelector('.layer .val')?.textContent === 'MacBook Pro Microphone'")
                try await click("#back")
                try await click("[data-pane=Remote]")
                try await when("document.querySelector('[data-forget]')")
                try await shoot("remote")
                try await click("#back")
                try await click("#back")
                try await click("#mic")
                try await when("document.getElementById('rec')?.hidden === false")
                var live = PhoneMessage(.state, text: "Find trains to Florence", name: "listening")
                live.detail = "on fri"
                apply(visits.tell(live))
                try await when("document.getElementById('said')?.textContent === 'Find trains to Florence on fri' && document.querySelector('#said .un')?.textContent === ' on fri' && getComputedStyle(document.querySelector('#said .un')).opacity === '0.5'")
                try await Task.sleep(for: .seconds(4))
                try await shoot("talking")
                try await click("#mic")
                try await Task.sleep(for: .seconds(1))
                sentAt[1] = clock.now
                apply(pieces.enumerated().flatMap { visits.voice($0.offset + 1, $0.element) })
                for _ in 0..<150 where played.count < 3 { try await Task.sleep(for: .milliseconds(100)) }
                apply(visits.voice(4, whole))
                try await Task.sleep(for: .milliseconds(500))
                apply(visits.tell(.init(.silence)))
                try await Task.sleep(for: .seconds(Double(her.count) / rate + 1))
                sentAt[5] = clock.now
                apply(visits.voice(5, pieces[0]))
                try await Task.sleep(for: .milliseconds(300))
                apply(visits.tell(.init(.hold, on: true)))
                try await Task.sleep(for: .seconds(1))
                apply(visits.tell(.init(.hold, on: false)))
                for _ in 0..<100 where played.count < 4 { try await Task.sleep(for: .milliseconds(100)) }
                apply(visits.voice(6, Data("not a sound".utf8)))
                try await when("[...document.querySelectorAll('.chat .step')].some(p => p.textContent.startsWith('This browser couldn’t play part of her voice: '))")
                for _ in 0..<50 where played.count < 5 { try await Task.sleep(for: .milliseconds(100)) }
                for drop in 1...drops {
                    let dropped = clock.now, before = trusts.count
                    helper.send(.init(close: link))
                    try await when("document.getElementById('said')?.textContent === 'Reconnecting to Test Mac…'", seconds: 60)
                    if drop == 1 { try await shoot("reconnecting") }
                    apply(visits.tell(.init(.said, text: "While you were away \(drop)", name: "her")))
                    _ = try await phone.evaluate("(() => { document.getElementById('words').value = 'Are you there? \(drop)'; document.getElementById('ask').requestSubmit(); return {} })()")
                    try await when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'While you were away \(drop)')", seconds: 60)
                    if trusts.count > before { backs.append(dropped.duration(to: trusts[before])) }
                    for _ in 0..<100 where asks.count < drop + 1 { try await Task.sleep(for: .milliseconds(100)) }
                }
                apply(visits.tell(.init(.said, text: "Back", name: "her")))
                try await when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'Back') && !document.getElementById('said')?.textContent.startsWith('Reconnecting')")
                try await Task.sleep(for: .seconds(1))
                awayShown = try await phone.evaluate("({lines: [...document.querySelectorAll('.chat .her')].map(p => p.textContent).filter(text => text.startsWith('While you were away'))})")["lines"] as? [String] ?? []
            } catch { log.append("\(error)") }
            let seconds = sound.rate > 0 ? Double(sound.samples.count) / Double(sound.rate) : 0, loudest = sound.samples.map(abs).max() ?? 0
            let heard = played.map(\.id), endedAt = Dictionary(played.map { ($0.id, $0.at) }) { first, _ in first }
            func late(_ id: Int, from sent: Int, length: Double) -> Duration? { endedAt[id].flatMap { end in sentAt[sent].map { $0.duration(to: end) - .seconds(length) } } }
            let firstStart = late(1, from: 1, length: pieceSeconds), lastLate = late(3, from: 1, length: 3 * pieceSeconds), heldExtra = late(5, from: 5, length: pieceSeconds)
            let passed = log.count == 1 && seconds >= 3.5 && loudest > 0.05 && sound.afterOff == 0
                && heard == [1, 2, 3, 5, 6] && firstStart.map { $0 < .milliseconds(500) } == true && heldExtra.map { $0 > .milliseconds(900) && $0 < .milliseconds(1_500) } == true
                && log.first == "code \(phoneCode) from Chrome on Mac" && answered?.yes == true && answered?.faceID == true && visits.signIn.devices.count == 1
                && changes == ["General/Chimes to Off", "Control/Ask before to Every action", "Control/Apps she never looks at to Mail", "Jarvis: Calls you to Tony, Voice to Lewis, British"]
                && asks == ["Open Safari"] + (1...drops).map { "Are you there? \($0)" } && trusts.count == drops + 2 && left == 0 && unlocks == [true]
                && awayShown == (1...drops).map { "While you were away \($0)" } && backs.count == drops
            if !passed { failures += 1 }
            report("remote page round \(round)", passed, "\(log.joined(separator: "; ")), the page showed \(phoneCode); " + ["offered", "signed in", "asked", "answered", "changed"].map { "\($0) at \(times[$0].map(ms) ?? "never")" }.joined(separator: ", ") + "; Face ID answer \(answered.map { "yes \($0.yes), checked \($0.faceID)" } ?? "none"); changed \(changes.joined(separator: ", ")); sound \(String(format: "%.2f", seconds)) s at \(sound.rate) Hz, loudest \(String(format: "%.2f", loudest)), talk at \(times["talk"].map(ms) ?? "never"), first sound at \(times["sound"].map(ms) ?? "never"), \(sound.afterOff) samples after stopping; her voice played \(heard), the first piece began \(firstStart.map(ms) ?? "never") after sending, the third ended \(lastLate.map(ms) ?? "never") after its length, the silenced piece \(heard.contains(4) ? "finished" : "never finished"), the held piece ended \(heldExtra.map(ms) ?? "never") after its length, a broken piece \(heard.contains(6) ? "was shown as failed and reported" : "never reported"); after \(drops) dropped links the page was back \(backs.count) times, in \(backs.sorted().dropFirst(backs.count / 2).first.map(ms) ?? "never") at the median and \(backs.max().map(ms) ?? "never") at the slowest; of the lines said while away, \(awayShown.count) were shown, \(Set(awayShown).count) different and in order \(awayShown == awayShown.sorted { $0.localizedStandardCompare($1) == .orderedAscending }); \(asks.count - 1) requests asked while away were heard, \(Set(asks).count - 1) different; the visit ended \(left) times")
        }
        report("remote page", failures == 0, "\(failures) rounds failed")
    }

    private static func sandboxed(_ built: URL, as kind: String, in folder: URL) throws -> URL {
        guard kind != "none" else { return built }
        let copy = folder.appending(path: "samantha-remote"), entitlements = folder.appending(path: "remote.entitlements")
        try FileManager.default.copyItem(at: built, to: copy)
        let server = kind == "server" ? "<key>com.apple.security.network.server</key><true/>" : ""
        try """
            <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict><key>com.apple.security.app-sandbox</key><true/><key>com.apple.security.network.client</key><true/>\(server)</dict></plist>
            """.write(to: entitlements, atomically: true, encoding: .utf8)
        let sign = Process()
        sign.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        sign.arguments = ["--force", "--sign", "-", "--entitlements", entitlements.path, copy.path]
        try sign.run()
        sign.waitUntilExit()
        guard sign.terminationStatus == 0 else { throw BenchError("codesign failed") }
        return copy
    }

    private static func idle(_ file: URL, script: String, seconds: Int) async throws {
        let before = Set(webKitProcesses())
        let helper = try HelperProcess(file, echo: true)
        defer { helper.stop() }
        try await helper.next { $0.ready == true }
        helper.send(.init(load: script))
        helper.send(.init(listen: [.init(room: "idle", key: Data(repeating: 5, count: 32))]))
        try await helper.next { $0.listening != nil }
        try await Task.sleep(for: .seconds(5))
        let pids = [helper.pid] + webKitProcesses().filter { !before.contains($0) }
        let start = cpuSeconds(pids)
        try await Task.sleep(for: .seconds(seconds))
        let used = cpuSeconds(pids) - start
        report("remote idle", true, String(format: "%d processes used %.2f s of CPU in %d s, %.2f%% of one core", pids.count, used, seconds, used / Double(seconds) * 100))
        let pages = webKitProcesses("com.apple.WebKit.WebContent").filter { !before.contains($0) }
        guard pages.count == 1 else { throw BenchError("\(pages.count) new web pages on this Mac, so the helper's can't be told apart") }
        kill(pages[0], SIGKILL)
        for _ in 0..<50 where helper.isRunning { try await Task.sleep(for: .milliseconds(100)) }
        report("remote web page gone", !helper.isRunning, helper.isRunning ? "the helper still runs without it" : "the helper stopped too")
    }

    private static func webKitProcesses(_ name: String = "com.apple.WebKit") -> [Int32] {
        shell("/bin/ps", ["-axo", "pid=,comm="]).split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 1)
            return parts.count == 2 && parts[1].contains(name) ? Int32(parts[0]) : nil
        }
    }

    private static func cpuSeconds(_ pids: [Int32]) -> Double {
        shell("/bin/ps", ["-o", "time=", "-p", pids.map(String.init).joined(separator: ",")]).split(separator: "\n").reduce(0) { total, line in
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Double($0) }
            return total + parts.reduce(0) { $0 * 60 + $1 }
        }
    }

    private static func shell(_ tool: String, _ arguments: [String]) -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = pipe
        try? process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    private static func phonePage(link: String, key: Data) -> String {
        """
        <!DOCTYPE html><meta charset=utf-8><script>\(link)</script><script>
        const KEY = Link.unbase64('\(key.base64EncodedString())')
        const phone = {
          async start() {
            this.signals = new Link.Signals(() => {})
            this.room = await Link.Room.of(KEY, 'test')
            this.signals.add(this.room)
            for (let i = 0; i < 100 && !this.signals.connected; i++) await Link.pause(100)
          },
          async dial() {
            const start = performance.now(), channel = await Link.dial(this.signals, this.room)
            return {channel, connectMs: Math.round(performance.now() - start)}
          },
          async run() {
            await this.start()
            const first = await this.dial()
            if (!first.channel) return {connected: false}
            const channel = first.channel, trips = []
            channel.send('trust')
            await Link.pause(300)
            for (let i = 0; i < 20; i++) {
              const start = performance.now(), back = new Promise(go => channel.onText = go)
              channel.send('ping ' + i)
              await back
              trips.push(performance.now() - start)
            }
            trips.sort((a, b) => a - b)
            const asked = performance.now(), picture = new Promise(go => channel.onBytes = (kind, bytes) => go(bytes.length))
            channel.send('picture')
            const pictureSize = await picture, pictureMs = Math.round(performance.now() - asked)
            const stranger = await this.dial()
            let strangerMs = null
            if (stranger.channel) {
              const opened = performance.now()
              await new Promise(go => { stranger.channel.onClose = go; setTimeout(go, 15000) })
              strangerMs = Math.round(performance.now() - opened)
            }
            return {connected: true, connectMs: first.connectMs, trips: `${trips[10].toFixed(1)} typical, ${trips.at(-1).toFixed(1)} worst`, pictureSize, pictureMs, strangerClosed: strangerMs !== null && strangerMs < 12000, strangerMs}
          },
          async flood(count) {
            const wrong = await Link.Room.of(Link.random(32), 'wrong')
            wrong.hash = this.room.hash
            let sent = 0
            for (let i = 0; i < count; i += 10) {
              const offers = []
              for (let j = 0; j < 10; j++) offers.push({offer_id: String(i + j).padStart(20, 'x'), offer: {type: 'offer', sdp: await wrong.seal({kind: 'offer', at: Date.now(), sdps: ['v=0']})}})
              for (const socket of this.signals.sockets.values()) this.signals.announce(socket, this.room, {numwant: 10, offers})
              sent += offers.length
            }
            await Link.pause(2000)
            return {sent}
          },
          async dialAgain() {
            const again = await this.dial()
            return {connected: !!again.channel, connectMs: again.connectMs}
          },
        }
        </script>
        """
    }
}

private final class HelperProcess: @unchecked Sendable {
    private let process = Process(), input = Pipe(), output = Pipe()
    private let encoder = JSONEncoder()
    private var iterator: AsyncStream<HelperWire.Event>.Iterator
    var pid: Int32 { process.processIdentifier }
    var isRunning: Bool { process.isRunning }

    init(_ file: URL, echo: Bool) throws {
        process.executableURL = file
        process.standardInput = input
        process.standardOutput = output
        let (events, continuation) = AsyncStream<HelperWire.Event>.makeStream()
        iterator = events.makeAsyncIterator()
        try process.run()
        let handle = output.fileHandleForReading
        Task { [weak self] in
            for try await line in handle.bytes.lines {
                guard let event = try? JSONDecoder().decode(HelperWire.Event.self, from: Data(line.utf8)) else { continue }
                if echo, let heard = event.heard { self?.answer(heard) } else { continuation.yield(event) }
            }
            continuation.finish()
        }
    }

    func send(_ command: HelperWire.Command) {
        guard var data = try? encoder.encode(command) else { return }
        data.append(0x0A)
        try? input.fileHandleForWriting.write(contentsOf: data)
    }

    @discardableResult
    func next(seconds: Int = 20, _ wanted: @Sendable (HelperWire.Event) -> Bool) async throws -> HelperWire.Event {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            guard let event = await iterator.next() else { throw BenchError("the helper stopped") }
            if wanted(event) { return event }
        }
        throw BenchError("the helper didn't answer in \(seconds) s")
    }

    func services(atLeast count: Int, seconds: Int) async throws -> Int {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while ContinuousClock.now < deadline {
            send(.init(status: true))
            if let status = try await next(seconds: 5, { $0.status != nil }).status, status.services >= count { return status.services }
            try await Task.sleep(for: .milliseconds(300))
        }
        throw BenchError("no introduction service reached in \(seconds) s")
    }

    private func answer(_ heard: HelperWire.Message) {
        guard let text = heard.text else { return }
        if text == "trust" { send(.init(trust: heard.link)) }
        if text.hasPrefix("ping") { send(.init(send: .init(link: heard.link, text: text))) }
        if text == "picture" { send(.init(send: .init(link: heard.link, kind: HelperWire.Message.picture, data: Data((0..<300_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })))) }
    }

    func stop() { end(process) }
}

private func end(_ process: Process) {
    guard process.isRunning else { return }
    process.terminate()
    for _ in 0..<30 where process.isRunning { usleep(100_000) }
    if process.isRunning { kill(process.processIdentifier, SIGKILL) }
}

private final class ChromePhone: @unchecked Sendable {
    private let process = Process(), folder: URL
    private var socket: URLSessionWebSocketTask?
    private var number = 0

    init(page: String?, address: String?, folder: URL, microphone: URL? = nil) async throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "phone.html")
        try page?.write(to: file, atomically: true, encoding: .utf8)
        let start = address ?? file.absoluteString
        process.executableURL = URL(fileURLWithPath: "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
        let fakeMicrophone = microphone.map { ["--use-fake-ui-for-media-stream", "--use-fake-device-for-media-stream", "--disable-features=AudioServiceSandbox", "--use-file-for-fake-audio-capture=\($0.path)"] } ?? []
        process.arguments = ["--headless=new", "--mute-audio", "--remote-debugging-port=0", "--user-data-dir=\(folder.appending(path: "profile").path)", "--no-first-run", "--no-default-browser-check"] + fakeMicrophone + [start]
        process.standardError = FileHandle.nullDevice
        try process.run()
        let portFile = folder.appending(path: "profile/DevToolsActivePort")
        for _ in 0..<100 where !FileManager.default.fileExists(atPath: portFile.path) { try await Task.sleep(for: .milliseconds(100)) }
        guard let port = try String(contentsOf: portFile, encoding: .utf8).split(separator: "\n").first else { throw BenchError("Chrome gave no port") }
        for _ in 0..<50 {
            let (data, _) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/json/list")!)
            let targets = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
            if let page = targets.first(where: { $0["type"] as? String == "page" && ($0["url"] as? String)?.hasPrefix(String(start.prefix(24))) == true }),
                let address = page["webSocketDebuggerUrl"] as? String
            {
                socket = URLSession.shared.webSocketTask(with: URL(string: address)!)
                socket?.maximumMessageSize = 16 << 20
                socket?.resume()
                return
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw BenchError("Chrome didn't open the page")
    }

    func evaluate(_ expression: String) async throws -> [String: Any] {
        let reply = try await command("Runtime.evaluate", ["expression": expression, "awaitPromise": true, "returnByValue": true])
        if let thrown = reply["exceptionDetails"] { throw BenchError("the page threw: \(thrown)") }
        return (reply["result"] as? [String: Any])?["value"] as? [String: Any] ?? [:]
    }

    func command(_ method: String, _ params: [String: Any]) async throws -> [String: Any] {
        number += 1
        let id = number
        let request: [String: Any] = ["id": id, "method": method, "params": params]
        try await socket?.send(.string(String(decoding: try JSONSerialization.data(withJSONObject: request), as: UTF8.self)))
        while let message = try await socket?.receive() {
            guard case .string(let text) = message, let reply = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], reply["id"] as? Int == id else { continue }
            if let error = reply["error"] { throw BenchError("Chrome refused \(method): \(error)") }
            return reply["result"] as? [String: Any] ?? [:]
        }
        throw BenchError("Chrome closed")
    }

    func stop() {
        socket?.cancel()
        end(process)
    }
}
