import SamanthaCore
import SamanthaSpeech

enum MicrophoneBench {
    static func run(_ options: Options) async throws {
        guard await AudioEngine.askForMicrophone() else { throw BenchError("The microphone isn't allowed yet") }
        let seconds = options.int("seconds", 20)
        for cancels in [true, false] { try await count(seconds, cancelsEcho: cancels) }
    }

    private static func count(_ seconds: Int, cancelsEcho: Bool) async throws {
        let audio = AudioEngine()
        try await audio.start(listening: true, cancelEcho: cancelsEcho)
        let began = ContinuousClock.now
        let noticing = Task {
            for await change in audio.changes { print("  after \(Int((ContinuousClock.now - began).milliseconds)) ms she notices: \(change)") }
        }
        defer { noticing.cancel() }
        let wanted = seconds * 1_000 / VoiceDetector.frameMilliseconds
        var frames = 0, empty = 0, emptyFrames = 0, run = 0, longest = 0, first: Int?
        for await frame in audio.frames {
            let zeros = frame.samples.count { $0 == 0 }
            (frames, empty) = (frames + 1, empty + zeros)
            if zeros == frame.samples.count {
                (emptyFrames, run) = (emptyFrames + 1, run + 1)
            } else {
                if first == nil { first = frames }
                run = 0
            }
            if first != nil { longest = max(longest, run) }
            if frames >= wanted { break }
        }
        let isCancelled = await audio.cancelsEcho
        print("\(await audio.inputDescription), echo \(isCancelled ? "cancelled" : "not cancelled"), \(seconds) s")
        await audio.stop()
        print("  first sound after \(first.map { "\(($0 - 1) * VoiceDetector.frameMilliseconds) ms" } ?? "nothing at all")")
        print("  empty samples: \(empty) of \(frames * VoiceDetector.frameSamples), empty frames: \(emptyFrames) of \(frames)")
        print("  longest empty stretch once it had started: \(longest * VoiceDetector.frameMilliseconds) ms")
    }
}
