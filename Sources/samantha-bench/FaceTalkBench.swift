import AppKit
import SamanthaApp
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SamanthaSpeech
import Synchronization

@MainActor
enum FaceTalkBench {
    private typealias Step = (said: String?, what: String, seconds: Double, isSo: () async -> Bool)

    private static let calculator = "com.apple.calculator"
    static let voices = ["Daniel", "Karen", "Samantha"]

    static func run(_ options: Options) async throws {
        try EndToEnd.needAccessibility()
        guard !ScreenLock.isLocked else { throw BenchError("Unlock this Mac first") }
        guard NSRunningApplication.runningApplications(withBundleIdentifier: Samantha.identifier).isEmpty else { throw BenchError("Quit Samantha first, or two of her would share the screen") }
        let runs = options.int("runs", 3), folder = URL.temporaryDirectory.appending(path: "samantha-face-talk-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        let own = try TrialHome(in: folder), log = folder.appending(path: "talk.txt")
        defer {
            own.forgetSettings()
            try? FileManager.default.removeItem(at: folder)
        }
        own.use(#"{"isRemoteOn":false,"hasChimes":false,"wakesByName":true,"faceAfter":300}"#)
        try own.useAI()
        let app = try await FaceBench.launch(calculator), about = options.string("talk", "")
        defer { app.terminate() }
        let window = try await FaceBench.shown(app)
        let samantha = try await own.launch(Bundle.main.bundleURL, ["face", "--talking", about, "--step", options.string("step", ""), "--runs", "\(runs)", "--log", log.path])
        let isOver = await TrialHome.ended(samantha, within: runs * 150 + 240)
        if !isOver { samantha.forceTerminate() }
        print((try? String(contentsOf: log, encoding: .utf8)) ?? "FAIL  she wrote nothing")
        for day in await History(folder: own.data.appending(path: "History", directoryHint: .isDirectory)).days() {
            for moment in day.moments { print("  \(moment.kind.rawValue): \(moment.text)\(moment.detail.map { " (\($0))" } ?? "")") }
        }
        report("quit while she shows a window", isOver && window.frame == window.home, isOver ? "\(window.home) is \(window.frame ?? .zero)" : "she didn't quit")
    }

    static func talk(_ options: Options) -> Never {
        let microphone = PretendMicrophone(), runs = options.int("runs", 3), folder = URL(filePath: options.string("log", "")).deletingLastPathComponent()
        SamanthaApp.run(hearing: microphone.frames) { model in
            Task {
                do { try await converse(with: model, microphone, runs, only: options.string("step", ""), filmsIn: options.string("talking", "") == "film" ? folder : nil) } catch { print("FAIL  \(error)") }
                SamanthaApp.quit()
            }
        }
    }

    private static func converse(with model: AppModel, _ microphone: PretendMicrophone, _ runs: Int, only part: String, filmsIn folder: URL?) async throws {
        let face = try await waitFor("her, ready to listen", seconds: 200) { @MainActor in model.isReady ? model.face : nil }
        try await Task.sleep(for: .seconds(3))
        if part.isEmpty { try await showCost(of: face) }
        let heart = Heartbeat(), mark = MovingMark(), camera = try await Camera(shrunk: 2, mark: mark)
        defer {
            heart.stop()
            mark.close()
        }
        var failed = 0
        for round in 0..<runs {
            let (time, minutes) = [("five seconds", 5.0 / 60), ("fifteen seconds", 0.25), ("thirty seconds", 0.5)][round % 3], voice = voices[round % voices.count], film = try await film(for: round, in: folder)
            let all: [Step] = film.map { film in watching(film, with: model, face) } ?? [
                ("Hey Samantha, show yourself.", "she comes up", 10, { face.showing == .her }),
                ("Open Calculator.", "its window is in the middle", 15, { await showsCalculator(face) }),
                ("Stop showing it.", "only she is left, and Calculator stays open", 10, { face.showing == .her && isOpen }),
                ("Show my screen.", "the screen is back, and she still listens", 10, { face.showing == .nothing && model.status.state == .listening }),
                ("Can you show yourself?", "she is back", 10, { face.showing == .her }),
                ("Can I have my own screen back now?", "her AI gives the screen back", 20, { face.showing == .nothing }),
                ("I want to see you on the whole screen.", "her AI brings her up", 20, { face.showing == .her }),
                ("Good night.", "the screen is black, and she sleeps", 15, { face.showing == .black && model.status.state == .asleep }),
                ("Hey Samantha.", "her name brings her back", 10, { face.showing == .her && model.status.state != .asleep }),
                ("Come up after \(time).", "the setting is changed, and she is still up", 45, { minutesSet == minutes && face.isUp }),
                ("Go away.", "the screen is back, and she sleeps", 10, { face.showing == .nothing && model.status.state == .asleep }),
                (nil, "she comes back by herself \(time) later, with nobody at the Mac", 60 * minutes + 5, { face.isUp }),
                ("Hey Samantha, come up after five hours.", "the setting is changed again", 45, { minutesSet == 300 }),
                ("Go away.", "the screen is back, and she sleeps", 10, { face.showing == .nothing && model.status.state == .asleep }),
            ]
            let steps = part.isEmpty ? all : all.prefix(1) + all.dropFirst().filter { $0.said?.contains(part) == true }
            guard part.isEmpty || steps.count > 1 else { throw BenchError("No step says “\(part)”") }
            var spoken = try await Recordings.load("face-\(film == nil ? "" : "film-")\(part.isEmpty ? "" : "one-")\(voice)", steps.compactMap(\.said).map { Recordings.Item(text: $0, voice: "mac:\(voice)") })
            for step in steps {
                _ = heart.held()
                camera.clear()
                let start = CACurrentMediaTime(), moved = hasLine(face), wasSo = await step.isSo()
                let after = await say(step.said == nil ? [] : spoken.removeFirst(), to: microphone, seconds: step.seconds, until: step.isSo)
                let changed = CACurrentMediaTime(), moves = hasLine(face), isTouched = FaceKeeper.idle < changed - start, isRight = !wasSo && !isTouched && after != nil
                if !isRight { failed += 1 }
                report("\(voice): \(step.said.map { "“\($0)” " } ?? "")\(step.what)", isRight, wasSo ? "it was so before" : isTouched ? "someone touched the Mac" : after.map { "after \($0) ms" } ?? "\(face.showing), \(model.status.state), \(minutesSet.map { 60 * $0 } ?? 0) s set")
                _ = await until(seconds: 20) { [.listening, .asleep].contains(model.status.state) }
                try await Task.sleep(for: .seconds(1.5))
                let ended = CACurrentMediaTime(), held = heart.held()
                try await Task.sleep(for: .milliseconds(200))
                let screen = longest(camera.marks, start, ended), line = longest(camera.times, moved ? start : changed, moves ? ended : changed), away = longest(camera.times, moves ? start : changed, moves ? changed : ended)
                print("      at most: her main thread held up for \(Int(held)) ms, the screen stopped for \(screen) ms, \(moved || moves ? "her line still for \(line) ms while she was up" : "she wasn’t up")\(moved && moves ? "" : ", nothing else moving for \(away) ms")")
            }
            await film?.close()
        }
        if part.isEmpty {
            let last = try await Recordings.load("face-last", ["Hey Samantha, show yourself.", "Open Calculator."].map { Recordings.Item(text: $0, voice: "mac:\(voices[0])") })
            _ = await say(last[0], to: microphone, seconds: 10) { face.showing == .her }
            try await Task.sleep(for: .seconds(1.5))
            _ = await say(last[1], to: microphone, seconds: 15) { await showsCalculator(face) }
        }
        try await camera.stop()
        report("talking face to face", failed == 0, "\(failed) failed")
    }

    private static func showCost(of face: FaceKeeper) async throws {
        let resting = try await processor(for: 10)
        await face.wish(.show)
        try await Task.sleep(for: .seconds(2))
        let up = try await processor(for: 10)
        await face.wish(.hide)
        print(String(format: "      her processor time, of one core: %.1f%% with the screen as it is, %.1f%% with her on it", resting, up))
    }

    private static func hasLine(_ face: FaceKeeper) -> Bool { ![.nothing, .black].contains(face.showing) }

    private static func longest(_ times: [Double], _ start: Double, _ end: Double) -> Int {
        let moments = [start] + times.filter { $0 > start && $0 < end } + [end]
        return Int(zip(moments.dropFirst(), moments).map { ($0 - $1) * 1_000 }.max() ?? 0)
    }

    private static func film(for round: Int, in folder: URL?) async throws -> MovingWindow? {
        guard let own = folder?.appending(path: "film \(round)", directoryHint: .isDirectory) else { return nil }
        try FileManager.default.createDirectory(at: own, withIntermediateDirectories: true)
        return try await MovingWindow("QuickTime Player", in: own)
    }

    private static func watching(_ film: MovingWindow, with model: AppModel, _ face: FaceKeeper) -> [Step] {
        let isFull = { await ShownWindow.now(of: film.app, neverSeen: [])?.isFull }
        return [
            ("Hey Samantha, show yourself.", "she comes up", 10, { face.isUp }),
            ("Show me QuickTime Player.", "the film's window is in the middle", 15, { face.showing == .window }),
            ("Put the video in full screen.", "the film fills the screen, over her line", 45, { let isFull = await isFull(); return face.showing == .film && isFull == true }),
            ("Now leave full screen.", "the film is back in its window", 45, { let isFull = await isFull(); return face.showing == .window && isFull == false }),
            ("Go away.", "the screen is back, and she sleeps", 10, { face.showing == .nothing && model.status.state == .asleep }),
        ]
    }

    private static func processor(for seconds: Double) async throws -> Double {
        let before = FrameTimes.ownSeconds()
        try await Task.sleep(for: .seconds(seconds))
        return (FrameTimes.ownSeconds() - before) / seconds * 100
    }

    static func say(_ samples: [Float], to microphone: PretendMicrophone, seconds: Double, until isSo: () async -> Bool) async -> Int? {
        microphone.say(samples)
        _ = await until(seconds: 30) { microphone.isQuiet }
        let ended = ContinuousClock.now
        return await until(seconds: seconds, every: .milliseconds(100), isSo) ? Int((ContinuousClock.now - ended).milliseconds) : nil
    }

    private static var minutesSet: Double? {
        UserDefaults.standard.data(forKey: "preferences").flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["faceAfter"] as? Double
    }

    private static var isOpen: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: calculator).isEmpty }

    private static func showsCalculator(_ face: FaceKeeper) async -> Bool {
        guard face.showing == .window, let app = NSRunningApplication.runningApplications(withBundleIdentifier: calculator).first, let frame = await ShownWindow.now(of: app, neverSeen: [])?.home else { return false }
        return abs(frame.midX - NSScreen.screens[0].frame.width / 2) <= 1
    }
}

final class PretendMicrophone: Sendable {
    let frames: AsyncStream<AudioEngine.Frame>
    private let waiting = Mutex<[Float]>([])

    init() {
        let (frames, send) = AsyncStream<AudioEngine.Frame>.makeStream()
        self.frames = frames
        Task.detached(priority: .high) { [self] in
            let start = ContinuousClock.now
            for index in 1... {
                let heard = start + .milliseconds(index * VoiceDetector.frameMilliseconds)
                try await Task.sleep(until: heard, tolerance: .zero)
                send.yield(.init(samples: next(), heard: heard))
            }
        }
    }

    var isQuiet: Bool { waiting.withLock(\.isEmpty) }

    func say(_ samples: [Float]) { waiting.withLock { $0 += Recordings.inRoom(samples, then: 0) } }

    private func next() -> [Float] {
        let said = waiting.withLock { all in
            let now = Array(all.prefix(Stage.frame))
            all.removeFirst(now.count)
            return now
        }
        return said + (said.count..<Stage.frame).map { _ in Float.random(in: -0.001...0.001) }
    }
}
