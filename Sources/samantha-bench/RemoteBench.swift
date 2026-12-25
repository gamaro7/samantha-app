import AppKit
import SamanthaCore
import SamanthaRemote
import SamanthaSpeech
import SamanthaTesting

enum RemoteBench {
    static func run(_ options: Options) async throws {
        let limit = options.int("limit", 600)
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await measure(options) }
            group.addTask {
                try await Task.sleep(for: .seconds(limit))
                throw BenchError("no result in \(limit) s")
            }
            defer { group.cancelAll() }
            try await group.next()
        }
    }

    private static func measure(_ options: Options) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-remote-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer {
            endAll(in: folder)
            try? FileManager.default.removeItem(at: folder)
        }
        let app = options.string("app", "")
        if !app.isEmpty { return try await RemoteAppBench.run(URL(fileURLWithPath: app), folder: folder, shots: options.string("shots", "")) }
        let repo = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        let link = try String(contentsOf: repo.appending(path: "docs/remote/link.js"), encoding: .utf8)
        let script = try link + "\n" + String(contentsOf: repo.appending(path: "Support/remote-helper.js"), encoding: .utf8)
        let built = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appending(path: "samantha-remote")
        let isFree = options.string("sandbox", "") == "none"
        let helperFile = try isFree ? built : sandboxed(built, with: repo.appending(path: "Support/Remote.entitlements"), in: folder)
        if options.string("page", "") == "true" { return try await page(helperFile, script: script, folder: folder, repo: repo, runs: options.int("runs", 3), drops: options.int("drops", 1), isStrict: options.string("strict", "") == "true", shots: options.string("shots", "")) }
        let freezes = options.string("frozen", "").split(separator: ",").compactMap { Int($0) }
        if !freezes.isEmpty { return try await frozen(helperFile, script: script, folder: folder, repo: repo, for: freezes) }
        if options.string("strict", "") == "true" {
            return try await StrictBench.run(helperFile, script: script, page: { phonePage(link: link, key: $0, isStrict: true) }, folder: folder, runs: options.int("runs", 3))
        }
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
            helper.send(.init(listen: []))
            try await helper.next { $0.listening == [] }
            let late = Task {
                try await Task.sleep(for: .seconds(5))
                helper.send(.init(listen: [.init(room: "test", key: key)]))
            }
            let early = try await phone.evaluate("phone.dialAgain()")
            try await late.value
            try await Task.sleep(for: .seconds(1))
            helper.send(.init(status: true))
            let status = try await helper.next { $0.status != nil }.status
            let passed = result["connected"] as? Bool == true && after["connected"] as? Bool == true && early["connected"] as? Bool == true && result["strangerClosed"] as? Bool == true
            if !passed { failures += 1 }
            report("remote round \(round)", passed, """
                \(isFree ? "no sandbox" : "in its sandbox"), \(services) of 2 services in \(ms(joined)); \
                connected in \(result["connectMs"] ?? "-") ms; 20 round trips \(result["trips"] ?? "-") ms; \
                a \(result["pictureSize"] ?? "-") byte picture in \(result["pictureMs"] ?? "-") ms; \
                a link that never signed in closed after \(result["strangerMs"] ?? "-") ms; \
                \(flood["sent"] ?? "-") offers with another key, helper refused \(status?.refused ?? -1); \
                then connected again in \(after["connectMs"] ?? "-") ms, \
                and in \(early["connectMs"] ?? "-") ms when it called 5 s before the Mac listened
                """)
        }
        if options.int("idle", 0) > 0 { try await idle(helperFile, script: script, seconds: options.int("idle", 0)) }
        report("remote", failures == 0, "\(failures) rounds failed")
    }

    @MainActor
    private static func page(_ helperFile: URL, script: String, folder: URL, repo: URL, runs: Int, drops: Int, isStrict: Bool, shots: String) async throws {
        let port = 8_767, origin = "http://localhost:\(port)"
        let server = try await serveDocs(of: repo, on: port)
        defer { end(server) }
        let voice = record("Find trains to Florence on Friday, and put the cheapest one in my calendar.", as: "voice", at: 48_000, in: folder), rate = KokoroVoice.sampleRate
        let herFile = record("Three trains leave for Florence on Friday. The cheapest one leaves at nine. Shall I put it in your calendar?", as: "her", at: 24_000, in: folder)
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
            let phone = try await ChromePhone(page: nil, address: "\(origin)/remote/", folder: folder.appending(path: "page-\(round)"), microphone: voice)
            defer { phone.stop() }
            try await phone.reload(running: soundCanStop + (isStrict ? blocksDirect : ""))
            try await phone.addPasskeys()
            var log: [String] = [], times: [String: Duration] = [:], step = Data(repeating: 9, count: 32), answered: (yes: Bool, faceID: Bool)?, changes: [String] = [], sound: (rate: Int, samples: [Float], afterOff: Int) = (0, [], 0), isTalking = false, played: [(id: Int, at: ContinuousClock.Instant)] = [], sentAt: [Int: ContinuousClock.Instant] = [:]
            var link = "", trusts: [ContinuousClock.Instant] = [], asks: [String] = [], unlocks: [Bool] = [], left = 0, awayShown: [String] = [], backs: [Duration] = []
            var comesBack = false, screens: [Bool] = []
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
                            PhoneSetting(.remote, "Cover", note: "Hides every screen from the device’s first request. A touch at the Mac locks it", .toggle, value: "On"),
                            PhoneSetting(.remote, "Cover shows", .choice, value: "Her animation", options: ["Her animation", "Black"]),
                            PhoneSetting(.ai, "AI in use", .info, value: "DeepSeek", isAtMacOnly: true),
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
                        guard answered == nil else { break }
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
                    case .screen(let on): screens.append(on)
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
            func shoot(_ name: String, isWide: Bool = false) async throws { try await phone.shoot("\(name)-\(round)", to: shots, isDark: round % 2 == 0, isWide: isWide) }
            var phoneCode = "", offeredPasskeys = 0, places: [String] = []
            func place() async throws {
                places.append(try await phone.evaluate("""
                    ({at: ['.wordmark', '.panel', '[data-slot=title]', '[data-slot=main]', '#how'].map(part => {
                        const box = document.querySelector(part).getBoundingClientRect()
                        return [box.x, box.y + document.getElementById('gate').scrollTop, box.width, box.height].map(Math.round)
                    }).join(' ')})
                    """)["at"] as? String ?? "")
            }
            do {
                try await phone.when("document.getElementById('go') && document.getElementById('new')")
                try await shoot("sign-in")
                try await place()
                _ = try await phone.evaluate("""
                    navigator.credentials.create({publicKey: {challenge: new Uint8Array(32), rp: {id: 'localhost', name: 'Samantha'}, user: {id: new Uint8Array(16), name: 'Old', displayName: 'Old'},
                        pubKeyCredParams: [{type: 'public-key', alg: -7}], authenticatorSelection: {residentKey: 'required', userVerification: 'required'}}}).then(() => ({}))
                    """)
                if round.isMultiple(of: 2) {
                    _ = try await phone.evaluate("(() => { location.hash = 'pair=\(secret.base64URL)'; return {} })()")
                } else {
                    try await phone.click("#new")
                    func paste(_ code: String) async throws {
                        _ = try await phone.evaluate("(() => { document.getElementById('link').value = '\(origin)/remote/#pair=\(code)'; document.getElementById('paste').requestSubmit(); return {} })()")
                    }
                    try await paste("short")
                    try await phone.when("document.getElementById('hint').textContent.startsWith('That isn’t a pairing link.')")
                    try await shoot("pair")
                    try await place()
                    try await paste(secret.base64URL)
                }
                try await Task.sleep(for: .seconds(1))
                try await phone.when("document.getElementById('make')")
                try await place()
                _ = try await phone.evaluate("(() => { document.getElementById('make').click(); return {} })()")
                try await phone.when("document.querySelector('.big')")
                try await place()
                phoneCode = try await phone.evaluate("({code: document.querySelector('.big').textContent})")["code"] as? String ?? ""
                if round == 1 {
                    try await Task.sleep(for: .seconds(Relay.signInTime + 2))
                    try await phone.when("document.querySelector('.big')?.textContent === '\(phoneCode)'", seconds: 1)
                }
                apply(visits.pair(sealer: sealer))
                try await phone.when("document.getElementById('go')")
                _ = try await phone.evaluate("(() => { const get = navigator.credentials.get.bind(navigator.credentials); navigator.credentials.get = asked => { window.offered = asked.publicKey.allowCredentials.length; return get(asked) }; document.getElementById('go').click(); return {} })()")
                try await phone.when("document.getElementById('words')")
                offeredPasskeys = try await phone.evaluate("({count: window.offered})")["count"] as? Int ?? 0
                apply(visits.tell(.init(.state, text: "Samantha is getting ready", name: "thinking", on: false)))
                try await phone.when("['words', 'mic'].every(id => document.getElementById(id).disabled) && document.getElementById('said').textContent === 'Samantha is getting ready'")
                try await shoot("waiting")
                apply(visits.tell(.init(.state, text: "Asleep", name: "paused")))
                try await phone.when("['words', 'mic'].every(id => !document.getElementById(id).disabled) && document.activeElement?.id === 'words'")
                apply(visits.askToUnlock("Samantha can unlock it and work on it."))
                try await phone.when("document.getElementById('unlock')")
                try await shoot("locked")
                try await place()
                try await phone.click("#unlock")
                for _ in 0..<100 where unlocks.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
                apply(visits.tell(.init(.locked, on: false)))
                try await phone.when("document.getElementById('gate').hidden")
                _ = try await phone.evaluate("(() => { document.getElementById('words').value = 'Open Safari'; document.getElementById('ask').requestSubmit(); return {} })()")
                try await phone.when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'You said: Open Safari')")
                try await phone.when("document.getElementById('yes')?.textContent === 'Delete' && document.getElementById('no')?.textContent === 'Keep it' && document.querySelector('.card q')?.textContent === 'From Documents, with its 3 versions'")
                try await Task.sleep(for: .milliseconds(700))
                try await shoot("talk-wide", isWide: true)
                try await shoot("talk")
                _ = try await phone.evaluate("(() => { document.getElementById('yes').click(); return {} })()")
                for _ in 0..<100 where answered == nil { try await Task.sleep(for: .milliseconds(100)) }
                let asked = visits.ask("Quit Pages?", about: Data(), faceID: false)
                guard case .send(_, let quitting)? = asked.first else { throw BenchError("No card went out") }
                apply(asked)
                try await phone.when("document.querySelector('.card b')?.textContent === 'Quit Pages?'")
                apply(visits.close(quitting.id ?? ""))
                try await phone.when("!document.querySelector('.card')")
                try await phone.click("#gear")
                try await shoot("settings")
                try await phone.click("[data-pane=General]")
                try await phone.click("[data-id=\"General/Chimes\"]")
                for _ in 0..<100 where changes.count < 1 { try await Task.sleep(for: .milliseconds(100)) }
                try await phone.click("#back")
                try await phone.click("[data-pane=Control]")
                try await phone.when("document.querySelector('[data-id=\"Control/Ask before\"]')")
                _ = try await phone.evaluate("(() => { const s = document.querySelector('[data-id=\"Control/Ask before\"]'); s.value = 'Every action'; s.dispatchEvent(new Event('change')); return {} })()")
                for _ in 0..<100 where changes.count < 2 { try await Task.sleep(for: .milliseconds(100)) }
                _ = try await phone.evaluate("(() => { document.querySelector('[data-item=Mail]').click(); return {} })()")
                for _ in 0..<100 where changes.count < 3 { try await Task.sleep(for: .milliseconds(100)) }
                try await shoot("control")
                try await phone.click("#back")
                try await phone.click("[data-pane=Characters]")
                try await phone.click("[data-edit=Jarvis]")
                try await phone.when("document.querySelector('[data-field=\"Calls you\"]')")
                _ = try await phone.evaluate("(() => { document.querySelector('[data-field=\"Calls you\"]').value = 'Tony'; document.querySelector('[data-field=\"Voice\"]').value = 'Lewis, British'; return {} })()")
                try await shoot("profile")
                try await phone.click("#save")
                for _ in 0..<100 where changes.count < 4 { try await Task.sleep(for: .milliseconds(100)) }
                try await phone.click("#back")
                try await phone.click("[data-pane=AI]")
                try await phone.when("document.querySelector('.layer select, .layer .sw') === null && document.querySelector('.layer .val')?.textContent === 'DeepSeek'")
                try await phone.click("#back")
                try await phone.click("[data-pane=Remote]")
                try await phone.when("document.querySelector('[data-forget]')")
                try await shoot("remote")
                try await phone.click("#back")
                try await phone.click("#back")
                try await phone.click("#mic")
                try await phone.when("document.getElementById('rec')?.hidden === false")
                var live = PhoneMessage(.state, text: "Find trains to Florence", name: "listening")
                live.detail = "on fri"
                apply(visits.tell(live))
                try await phone.when("document.getElementById('said')?.textContent === 'Find trains to Florence on fri' && document.querySelector('#said .un')?.textContent === ' on fri' && getComputedStyle(document.querySelector('#said .un')).opacity === '0.5'")
                try await Task.sleep(for: .seconds(4))
                try await shoot("talking")
                try await phone.click("#mic")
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
                try await phone.when("[...document.querySelectorAll('.chat .step')].some(p => p.textContent.startsWith('This browser couldn’t play part of her voice: '))")
                for _ in 0..<50 where played.count < 5 { try await Task.sleep(for: .milliseconds(100)) }
                _ = try await phone.evaluate("(() => { const sound = window.sounds.at(-1); sound.isStuck = true; sound.suspend(); return {} })()")
                apply(visits.voice(7, pieces[0]))
                try await phone.when("[...document.querySelectorAll('.chat .step')].some(p => p.textContent === 'Tap anywhere to hear her.')")
                let isHeldBack = played.count == 5
                try await phone.click("#said")
                for _ in 0..<100 where played.count < 6 { try await Task.sleep(for: .milliseconds(100)) }
                comesBack = isHeldBack && played.count == 6
                for (look, stops) in [("thinking", true), ("acting", true), ("speaking", true), ("needs", true), ("listening", false), ("paused", false)] {
                    apply(visits.tell(.init(.state, text: look, name: look)))
                    try await phone.when("document.getElementById('said').textContent === '\(look)' && document.getElementById('stop').disabled === \(!stops)")
                }
                func shows(_ width: Int?) async throws {
                    try await phone.when("[...document.querySelectorAll('.shot')].map(shot => shot.naturalWidth).join() === '\(width.map(String.init) ?? "")'")
                }
                try await phone.click("#screen")
                for _ in 0..<50 where screens.count < 1 { try await Task.sleep(for: .milliseconds(100)) }
                for width in [40, 60, 80] {
                    apply(visits.showChange(try blank(width)))
                    try await shows(width)
                    for _ in 0..<50 where !visits.awaitsPicture { try await Task.sleep(for: .milliseconds(100)) }
                }
                try await shoot("screen")
                try await phone.click("#screen")
                try await shows(nil)
                apply(visits.show(try blank(100)))
                try await Task.sleep(for: .milliseconds(500))
                try await shows(nil)
                apply(visits.ask("Send it?", choices: (no: "No", yes: "Send"), about: Data("send".utf8), faceID: false))
                try await shows(100)
                try await Task.sleep(for: .milliseconds(700))
                try await phone.click("#no")
                try await shows(nil)
                try await phone.click("#voice")
                try await phone.when("document.getElementById('voice').getAttribute('aria-pressed') === 'false' && localStorage.getItem('voice') === 'off'")
                sentAt[8] = clock.now
                apply(visits.voice(8, whole))
                for _ in 0..<50 where played.count < 7 { try await Task.sleep(for: .milliseconds(100)) }
                try await phone.click("#voice")
                try await phone.when("document.getElementById('voice').getAttribute('aria-pressed') === 'true' && localStorage.getItem('voice') === 'on'")
                _ = try await phone.evaluate("window.sounds.at(-1).suspend().then(() => ({}))")
                apply(visits.voice(9, pieces[0]))
                for _ in 0..<50 where played.count < 8 { try await Task.sleep(for: .milliseconds(100)) }
                for drop in 1...drops {
                    let dropped = clock.now, before = trusts.count
                    helper.send(.init(close: link))
                    try await phone.when("document.getElementById('said')?.textContent === 'Reconnecting to Test Mac…'", seconds: 60)
                    if drop == 1 { try await shoot("reconnecting") }
                    apply(visits.tell(.init(.said, text: "While you were away \(drop)", name: "her")))
                    _ = try await phone.evaluate("(() => { document.getElementById('words').value = 'Are you there? \(drop)'; document.getElementById('ask').requestSubmit(); return {} })()")
                    try await phone.when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'While you were away \(drop)')", seconds: 60)
                    if trusts.count > before { backs.append(dropped.duration(to: trusts[before])) }
                    for _ in 0..<100 where asks.count < drop + 1 { try await Task.sleep(for: .milliseconds(100)) }
                }
                apply(visits.tell(.init(.said, text: "Back", name: "her")))
                try await phone.when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'Back') && !document.getElementById('said')?.textContent.startsWith('Reconnecting')")
                try await Task.sleep(for: .seconds(1))
                awayShown = try await phone.evaluate("({lines: [...document.querySelectorAll('.chat .her')].map(p => p.textContent).filter(text => text.startsWith('While you were away'))})")["lines"] as? [String] ?? []
                apply(visits.disconnect(saying: "Disconnected at the Mac."))
                try await phone.when("document.getElementById('go') && document.body.innerText.includes('Disconnected at the Mac.')", seconds: 5)
            } catch { log.append("\(error)") }
            let seconds = sound.rate > 0 ? Double(sound.samples.count) / Double(sound.rate) : 0, loudest = sound.samples.map(abs).max() ?? 0
            let heard = played.map(\.id), endedAt = Dictionary(played.map { ($0.id, $0.at) }) { first, _ in first }
            func late(_ id: Int, from sent: Int, length: Double) -> Duration? { endedAt[id].flatMap { end in sentAt[sent].map { $0.duration(to: end) - .seconds(length) } } }
            let firstStart = late(1, from: 1, length: pieceSeconds), lastLate = late(3, from: 1, length: 3 * pieceSeconds), heldExtra = late(5, from: 5, length: pieceSeconds), silent = late(8, from: 8, length: 0)
            let passed = log.count == 1 && offeredPasskeys == 1 && places.count == (round.isMultiple(of: 2) ? 4 : 5) && Set(places).count == 1 && seconds >= 3.5 && loudest > 0.05 && sound.afterOff == 0
                && heard == [1, 2, 3, 5, 6, 7, 8, 9] && comesBack && screens == [true, false] && silent.map { $0 < .milliseconds(500) } == true && firstStart.map { $0 < .milliseconds(500) } == true && heldExtra.map { $0 > .milliseconds(900) && $0 < .milliseconds(1_500) } == true
                && log.first == "code \(phoneCode) from Chrome on Mac" && answered?.yes == true && answered?.faceID == true && visits.signIn.devices.count == 1
                && changes == ["General/Chimes to Off", "Control/Ask before to Every action", "Control/Apps she never looks at to Mail", "Jarvis: Calls you to Tony, Voice to Lewis, British"]
                && asks == ["Open Safari"] + (1...drops).map { "Are you there? \($0)" } && trusts.count == drops + 2 && left == 1 && unlocks == [true]
                && awayShown == (1...drops).map { "While you were away \($0)" } && backs.count == drops
            if !passed { failures += 1 }
            report("remote page round \(round)", passed, "\(log.joined(separator: "; ")), the page showed \(phoneCode); its card in \(Set(places).count) place over \(places.count) views; " + ["offered", "signed in", "asked", "answered", "changed"].map { "\($0) at \(times[$0].map(ms) ?? "never")" }.joined(separator: ", ") + "; Face ID answer \(answered.map { "yes \($0.yes), checked \($0.faceID)" } ?? "none"); changed \(changes.joined(separator: ", ")); sound \(String(format: "%.2f", seconds)) s at \(sound.rate) Hz, loudest \(String(format: "%.2f", loudest)), talk at \(times["talk"].map(ms) ?? "never"), first sound at \(times["sound"].map(ms) ?? "never"), \(sound.afterOff) samples after stopping; her voice played \(heard), the first piece began \(firstStart.map(ms) ?? "never") after sending, the third ended \(lastLate.map(ms) ?? "never") after its length, the silenced piece \(heard.contains(4) ? "finished" : "never finished"), the held piece ended \(heldExtra.map(ms) ?? "never") after its length, a broken piece \(heard.contains(6) ? "was shown as failed and reported" : "never reported"), stopped sound \(comesBack ? "came back at a tap" : "stayed off"); after \(drops) dropped links the page was back \(backs.count) times, in \(backs.sorted().dropFirst(backs.count / 2).first.map(ms) ?? "never") at the median and \(backs.max().map(ms) ?? "never") at the slowest; of the lines said while away, \(awayShown.count) were shown, \(Set(awayShown).count) different and in order \(awayShown == awayShown.sorted { $0.localizedStandardCompare($1) == .orderedAscending }); \(asks.count - 1) requests asked while away were heard, \(Set(asks).count - 1) different; the visit ended \(left) times")
        }
        report("remote page", failures == 0, "\(failures) rounds failed")
    }

    private static func blank(_ width: Int) throws -> Data {
        guard let context = CGContext(data: nil, width: width, height: 40, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
            let image = context.makeImage(), let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [:])
        else { throw BenchError("no picture") }
        return jpeg
    }

    private static func record(_ words: String, as name: String, at rate: Int, in folder: URL) -> URL {
        let file = folder.appending(path: "\(name).wav")
        _ = shell("/usr/bin/say", ["-o", file.path, "--data-format=LEI16@\(rate)", words])
        return file
    }

    private static func frozen(_ helperFile: URL, script: String, folder: URL, repo: URL, for freezes: [Int]) async throws {
        let port = 8_767, server = try await serveDocs(of: repo, on: port), voice = record("Open Safari.", as: "voice", at: 48_000, in: folder)
        defer { end(server) }
        var failures = 0
        for (index, seconds) in freezes.enumerated() {
            let answers = try await freeze(seconds, helperFile, script: script, folder: folder.appending(path: "frozen-\(index)-s"), voice: voice, origin: "http://localhost:\(port)")
            if !answers { failures += 1 }
        }
        report("remote frozen", failures == 0, "\(failures) of \(freezes.count) failed")
    }

    @MainActor
    private static func freeze(_ seconds: Int, _ helperFile: URL, script: String, folder: URL, voice: URL, origin: String) async throws -> Bool {
        let sealer = Sealer(file: folder.appending(path: "Seal"), chip: .software), clock = ContinuousClock()
        var visits = Visits(signIn: SignIn(origin: origin, site: "localhost"), version: "1.6.0", mac: "Test Mac")
        let helper = try HelperProcess(helperFile, echo: false)
        defer { helper.stop() }
        try await helper.next { $0.ready == true }
        helper.send(.init(load: script))
        let secret = visits.invite()
        helper.send(.init(listen: visits.rooms(sealer: sealer)))
        _ = try await helper.services(atLeast: 1, seconds: 15)
        let phone = try await ChromePhone(page: nil, address: "\(origin)/remote/#pair=\(secret.base64URL)", folder: folder, microphone: voice)
        defer { phone.stop() }
        try await phone.addPasskeys()
        var link = "", links = 0, dropped: ContinuousClock.Instant?, unlocks: [Bool] = [], refused = 0
        func apply(_ effects: [Visits.Effect]) {
            for effect in effects {
                if case .trust(let trusted) = effect { (link, links) = (trusted, links + 1) }
                if case .unlock(let isChecked) = effect { unlocks.append(isChecked) }
                if case .shutOut = effect { refused += 1 }
                if case .ask(let text) = effect { apply(visits.tell(.init(.said, text: "You said: \(text)", name: "her"))) }
                if let command = visits.command(for: effect, sealer: sealer) { helper.send(command) }
            }
        }
        let pump = Task { @MainActor in
            while !Task.isCancelled, let event = try? await helper.next(seconds: 120, { _ in true }) {
                if event.closed != nil, visits.visitor != nil { dropped = clock.now }
                apply(visits.received(event))
            }
        }
        defer { pump.cancel() }
        func ask(_ text: String) async throws -> Duration {
            let asked = clock.now
            _ = try await phone.evaluate("(() => { document.getElementById('words').value = '\(text)'; document.getElementById('ask').requestSubmit(); return {} })()")
            try await phone.when("[...document.querySelectorAll('.chat .her')].some(p => p.textContent === 'You said: \(text)')", seconds: 40)
            return asked.duration(to: clock.now)
        }
        try await phone.when("document.getElementById('make')")
        _ = try await phone.evaluate("(() => { document.getElementById('make').click(); return {} })()")
        while visits.signIn.pending == nil { try await Task.sleep(for: .milliseconds(100)) }
        apply(visits.pair(sealer: sealer))
        try await phone.when("document.getElementById('go')")
        try await phone.click("#go")
        try await phone.when("document.getElementById('words')")
        apply(visits.tell(.init(.state, text: "Listening", name: "listening")))
        try await phone.when("!document.getElementById('words').disabled")
        let before = try await ask("before"), opened = links
        phone.freeze(true)
        let frozen = clock.now
        try await Task.sleep(for: .seconds(seconds))
        phone.freeze(false)
        let after = try? await ask("after")
        report("remote frozen for \(seconds) s", after != nil, """
            answered in \(ms(before)) before and \(after.map { ms($0) } ?? "never") after; the Mac \(dropped.map { "let go after \(ms(frozen.duration(to: $0)))" } ?? "kept the link"), \
            the page connected again \(links - opened) times
            """)
        guard after != nil else { return false }
        _ = try await phone.evaluate("""
            (() => {
                const receive = Link.Signals.prototype.receive
                let until
                Link.Signals.prototype.receive = function (socket, data) {
                    if (JSON.parse(data).answer) until ??= performance.now() + 1000
                    return performance.now() < until ? undefined : receive.call(this, socket, data)
                }
                return {}
            })()
            """)
        helper.send(.init(close: link))
        let lost = try? await ask("lost")
        let isQuick = report("remote link dropped, the Mac’s first answer lost", lost.map { $0 < .seconds(10) } == true, lost.map { "back and answered in \(ms($0))" } ?? "never back")
        let touched = "Someone touched this Mac, so it locked. Samantha can unlock it."
        do {
            try await phone.click("#mic")
            try await phone.when("document.getElementById('rec')?.hidden === false")
            apply(visits.shutOut())
            _ = try await phone.evaluate("(() => { document.getElementById('words').value = 'too early'; document.getElementById('ask').requestSubmit(); return {} })()")
            for _ in 0..<50 where refused == 0 { try await Task.sleep(for: .milliseconds(100)) }
            apply(visits.askToUnlock(touched))
            try await phone.when("document.getElementById('rec').hidden && document.getElementById('gate').innerText.includes('\(touched)')")
            try await phone.click("#unlock")
            for _ in 0..<50 where unlocks.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
            apply(visits.tell(.init(.locked, on: false)))
            try await phone.when("document.getElementById('gate').hidden")
            let unlocked = try await ask("unlocked"), early = try await phone.evaluate("({said: document.getElementById('chat').innerText.includes('You said: too early')})")["said"] as? Bool
            return report("remote locked by a touch", refused == 1 && unlocks == [true] && early == false, "a request before the unlock did nothing, and the first one after it was answered in \(ms(unlocked))") && isQuick
        } catch { return report("remote locked by a touch", false, "\(error)") }
    }

    private static func sandboxed(_ built: URL, with entitlements: URL, in folder: URL) throws -> URL {
        let copy = folder.appending(path: "samantha-remote")
        try FileManager.default.copyItem(at: built, to: copy)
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

    static func cpuSeconds(_ pids: [Int32]) -> Double {
        shell("/bin/ps", ["-o", "time=", "-p", pids.map(String.init).joined(separator: ",")]).split(separator: "\n").reduce(0) { total, line in
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: ":").compactMap { Double($0) }
            return total + parts.reduce(0) { $0 * 60 + $1 }
        }
    }

    private static let soundCanStop = """
        window.AudioContext = class extends AudioContext {
          constructor() {
            super()
            window.sounds = [...window.sounds ?? [], this]
          }
          resume() { return this.isStuck ? new Promise(() => {}) : super.resume() }
        }

        """

    private static let blocksDirect = """
        window.RTCPeerConnection = class extends RTCPeerConnection {
          constructor(how) {
            const near = how.iceTransportPolicy === 'relay'
            super(near ? how : {iceTransportPolicy: 'relay', iceServers: []})
            if (near) window.door = Number(how.iceServers[0].urls.match(/:(\\d+)\\?/)[1])
          }
        }
        """

    private static func phonePage(link: String, key: Data, isStrict: Bool = false) -> String {
        """
        <!DOCTYPE html><meta charset=utf-8><script>\(link)</script><script>
        const KEY = Link.unbase64('\(key.base64EncodedString())')
        \(isStrict ? blocksDirect : "")
        const phone = {
          async start() {
            this.signals = new Link.Signals()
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
          async callsAndLeaves() {
            this.asked = {kind: 'near', at: Date.now(), id: 'left'}
            return {port: (await this.signals.call(this.room, this.asked, 12))?.port}
          },
          async repeatsItself() { return {port: (await this.signals.call(this.room, this.asked, 5))?.port} },
        }
        </script>
        """
    }
}
