import CoreAudio
import Foundation
import SamanthaApp
import SamanthaCore
import SamanthaSpeech

@MainActor
enum ReopeningBench {
    private static var isLocked = false

    static func run(_ options: Options) async throws {
        let folder = URL.temporaryDirectory.appending(path: "samantha-reopening-\(ProcessInfo.processInfo.processIdentifier)", directoryHint: .isDirectory)
        let own = try TrialHome(in: folder), log = folder.appending(path: "reopening.txt")
        defer {
            own.forgetSettings()
            try? FileManager.default.removeItem(at: folder)
        }
        own.use(#"{"isRemoteOn":false,"hasFace":false,"wakesByName":true,"hasChimes":false,"keepsMacAwake":false}"#)
        let samantha = try await own.launch(Bundle.main.bundleURL, ["reopening", "--calling", "yes", "--runs", "\(options.int("runs", 20))", "--log", log.path])
        if await !TrialHome.ended(samantha, within: 600) { samantha.forceTerminate() }
        print((try? String(contentsOf: log, encoding: .utf8)) ?? "FAIL  she wrote nothing")
        try await openAlone(options.int("runs", 20))
    }

    static func call(_ options: Options) -> Never {
        let microphone = PretendMicrophone()
        SamanthaApp.run(hearing: microphone.frames, isLocked: { isLocked }) { model in
            Task {
                do { try await lockAndCall(model, microphone, options.int("runs", 20)) } catch { print("FAIL  \(error)") }
                SamanthaApp.quit()
            }
        }
    }

    private static var isCapturing: Bool {
        AudioObject.system.list(kAudioHardwarePropertyProcessObjectList).contains { $0.value(kAudioProcessPropertyPID, or: pid_t(0)) == getpid() && $0.value(kAudioProcessPropertyIsRunningInput, or: UInt32(0)) != 0 }
    }

    private static func tell(_ model: AppModel, isLocked now: Bool) {
        isLocked = now
        model.recheckLock()
    }

    private static func lockAndCall(_ model: AppModel, _ microphone: PretendMicrophone, _ runs: Int) async throws {
        _ = try await waitFor("her microphone", seconds: 200) { @MainActor in model.isReady && model.isMicrophoneOn ? true : nil }
        let call = try await Recordings.load("reopening", [Recordings.Item(text: "Hey Samantha.", voice: "mac:Daniel")])[0]
        var closed = Timings(), opened = Timings(), heard = 0, wrong: [String] = []
        for run in 1...runs {
            var start = ContinuousClock.now
            tell(model, isLocked: true)
            if await until(seconds: 10, { !model.isMicrophoneOn && !isCapturing }) { closed.add((ContinuousClock.now - start).milliseconds) } else { wrong.append("run \(run): still capturing") }
            _ = await FaceTalkBench.say(call, to: microphone, seconds: 1) { false }
            if model.status.state != .asleep { wrong.append("run \(run): she heard a call at a locked Mac") }
            start = .now
            tell(model, isLocked: false)
            async let answer = FaceTalkBench.say(call, to: microphone, seconds: 5) { @MainActor in model.status.state != .asleep }
            if await until(seconds: 10, { model.isMicrophoneOn && isCapturing }) { opened.add((ContinuousClock.now - start).milliseconds) } else { wrong.append("run \(run): never opened") }
            if await answer != nil { heard += 1 }
            if let problem = model.problem, problem != .shortcutTaken { wrong.append("run \(run): \(problem)") }
        }
        report("closed after a lock", closed.values.count == runs, closed.summary)
        report("open after unlocking", opened.values.count == runs, opened.summary)
        report("“Hey Samantha” said while unlocking is heard", heard == runs, "\(heard) of \(runs)")
        report("nothing heard at a locked Mac, and no problem shown", wrong.isEmpty, wrong.isEmpty ? "\(runs) of \(runs)" : wrong.joined(separator: ", "))
    }

    private static func openAlone(_ runs: Int) async throws {
        let audio = AudioEngine()
        var frames = audio.frames.makeAsyncIterator(), first = Timings()
        for _ in 0..<runs {
            try await audio.start(listening: false)
            try await Task.sleep(for: .milliseconds(500))
            let start = ContinuousClock.now
            try await audio.start(listening: true)
            while let frame = await frames.next(), frame.heard < start || frame.samples.allSatisfy({ $0 == 0 }) {}
            first.add((ContinuousClock.now - start).milliseconds)
        }
        await audio.stop()
        report("sound from the real microphone after it opens", first.values.count == runs, first.summary)
    }
}
