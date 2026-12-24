import AVFoundation
import SamanthaSpeech
import Synchronization
import Testing

@Suite struct SpeechRouteTests {
    private actor Mac: SpeechOutput {
        private(set) var calls: [String] = []
        func play(_ samples: [Float], played: @escaping @Sendable () -> Void) {
            calls.append("play \(samples.count)")
            played()
        }
        func hold(_ on: Bool) { calls.append("hold \(on)") }
        func silence() { calls.append("silence") }
    }

    private final class Phone: Sendable {
        let sent = Mutex<[SpeechRoute.ToPhone]>([])
        var send: @Sendable (SpeechRoute.ToPhone) -> Void { { say in self.sent.withLock { $0.append(say) } } }
        var said: [SpeechRoute.ToPhone] { sent.withLock { $0 } }
    }

    private final class Count: Sendable {
        let value = Mutex(0)
        var add: @Sendable () -> Void { { self.value.withLock { $0 += 1 } } }
        var now: Int { value.withLock { $0 } }
    }

    private let tone = (0..<12_000).map { Float(0.5 * sin(2 * .pi * 220 * Double($0) / KokoroVoice.sampleRate)) }

    @Test func herVoiceIsLosslessFLACAtHerOwnRate() throws {
        let flac = try Flac.encode(tone, rate: KokoroVoice.sampleRate)
        #expect(flac.prefix(4) == Data("fLaC".utf8))
        #expect(flac.count < tone.count * 2)
        let file = FileManager.default.temporaryDirectory.appending(path: "samantha-test-\(UUID().uuidString).flac")
        defer { try? FileManager.default.removeItem(at: file) }
        try flac.write(to: file)
        let read = try AVAudioFile(forReading: file)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: read.processingFormat, frameCapacity: AVAudioFrameCount(read.length)))
        try read.read(into: buffer)
        #expect(read.processingFormat.sampleRate == KokoroVoice.sampleRate && Int(buffer.frameLength) == tone.count)
        let back = Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
        #expect(zip(back, tone).map { abs($0 - $1) }.max()! <= 1.0 / 32_768)
    }

    @Test func aPieceThatCannotBeEncodedSaysWhy() {
        #expect {
            try Flac.encode(tone, rate: 0)
        } throws: { error in
            String(describing: error).hasPrefix("The Mac couldn’t encode her voice for the device (error ")
        }
    }

    @Test func withoutThePhoneHerVoiceGoesToTheMac() async {
        let mac = Mac(), route = SpeechRoute(mac: mac), done = Count()
        await route.play(tone, played: done.add)
        await route.hold(true)
        await route.silence()
        let calls = await mac.calls
        #expect(calls == ["play 12000", "hold true", "silence"] && done.now == 1)
    }

    @Test func onThePhoneEachPieceGoesNumberedAndCountsAsPlayedOnlyWhenThePhoneSaysSo() async throws {
        let mac = Mac(), route = SpeechRoute(mac: mac), phone = Phone(), done = Count()
        await route.usePhone(phone.send)
        await route.play(tone, played: done.add)
        await route.play(tone, played: done.add)
        let flac = try Flac.encode(tone, rate: KokoroVoice.sampleRate)
        let before = await mac.calls
        #expect(phone.said == [.voice(1, flac), .voice(2, flac)] && done.now == 0 && before.isEmpty)
        await route.played(1)
        await route.played(1)
        #expect(done.now == 1)
        await route.hold(true)
        await route.silence()
        await route.played(2)
        #expect(done.now == 1 && phone.said.suffix(2) == [.hold(true), .silence])
        let stopped = await mac.calls
        #expect(stopped == ["hold true", "silence"])
        await route.play(tone, played: done.add)
        await route.play(tone, played: done.add)
        await route.unheard()
        await route.played(3)
        #expect(done.now == 3, "Nobody hears them, so she goes on")
        await route.usePhone(nil)
        await route.play(tone, played: done.add)
        let after = await mac.calls
        #expect(done.now == 4 && phone.said.count == 6 && after.last == "play 12000")
    }
}
