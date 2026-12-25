import SamanthaCore
import SamanthaSpeech
import Testing

@Suite struct PhoneEarsTests {
    private let tone = [Float](repeating: 0.5, count: 1_200)

    @Test func thePhonesSoundBecomesWholeFramesOnlyWhileItTalks() async {
        let ears = PhoneEars(tick: .milliseconds(2))
        ears.hear(tone, rate: 16_000)
        #expect(ears.place == .mac)
        #expect(!ears.talk(false))
        #expect(ears.talk(true) && !ears.talk(true))
        #expect(ears.place == .phone)
        ears.hear(tone, rate: 16_000)
        ears.hear(tone, rate: 16_000)
        var frames = ears.frames.makeAsyncIterator()
        for _ in 0..<4 { #expect(await frames.next()?.samples == [Float](repeating: 0.5, count: VoiceDetector.frameSamples)) }
    }

    @Test func soundAtTheBrowsersRateIsMadeTheListenersRate() async {
        let ears = PhoneEars(tick: .milliseconds(2))
        #expect(ears.talk(true))
        for _ in 0..<100 { ears.hear([Float](repeating: 0.25, count: 4_800), rate: 48_000) }
        #expect(ears.talk(false))
        var frames = ears.frames.makeAsyncIterator(), heard = 0
        while let frame = await frames.next(), frame.samples.contains(where: { $0 != 0 }) { heard += frame.samples.count }
        ears.ended()
        #expect((158_000...160_000).contains(heard), "\(heard)")
    }

    @Test func soundAtARateNoBrowserUsesIsDropped() async {
        let ears = PhoneEars(tick: .milliseconds(2))
        #expect(ears.talk(true))
        for rate in [0, -48_000, 7_999, 192_001, Int.max] { ears.hear(tone, rate: rate) }
        #expect(ears.talk(false))
        var frames = ears.frames.makeAsyncIterator()
        #expect(await frames.next()?.samples == [Float](repeating: 0, count: VoiceDetector.frameSamples))
        ears.ended()
    }

    @Test func afterThePhoneStopsSilenceLetsTheLineEndThenTheMacIsHeardAgain() async {
        let ears = PhoneEars(tick: .milliseconds(2))
        #expect(ears.talk(true))
        ears.ended()
        #expect(ears.place == .phone)
        #expect(ears.talk(false))
        ears.hear(tone, rate: 16_000)
        var frames = ears.frames.makeAsyncIterator()
        for _ in 0..<3 { #expect(await frames.next()?.samples == [Float](repeating: 0, count: VoiceDetector.frameSamples)) }
        #expect(ears.place == .phone)
        ears.ended()
        #expect(ears.place == .mac)
    }

    @Test func whileTheMacsMicrophoneIsClosedOnlyADeviceIsHeard() {
        let ears = PhoneEars(tick: .milliseconds(2))
        ears.closeMac(true)
        #expect(ears.place == nil)
        #expect(ears.talk(true) && ears.place == .phone)
        #expect(ears.talk(false) && ears.place == .phone)
        ears.ended()
        #expect(ears.place == nil)
        ears.closeMac(false)
        #expect(ears.place == .mac)
    }

    @Test func aSentenceInTheRoomThatEndsOnceItIsClosedIsNoRequest() {
        let ears = PhoneEars(tick: .milliseconds(2)), said = HearingEvent.finished("send it", lastSound: .now)
        #expect(ears.placed(said)?.event == said && ears.placed(said)?.place == .mac)
        ears.closeMac(true)
        for event in [said, .nothing] { #expect(ears.placed(event)?.event == .nothing) }
        for event in [HearingEvent.started, .partial(LiveText(final: "send")), .paused] { #expect(ears.placed(event) == nil) }
        #expect(ears.placed(.failed("no sound"))?.event == .failed("no sound"))
        #expect(ears.talk(true))
        #expect(ears.placed(said)?.event == said && ears.placed(said)?.place == .phone)
    }

    @Test func talkingAgainWhileTheLastLineEndsKeepsOneStreamOfSilence() async {
        let tick = Duration.milliseconds(20), ears = PhoneEars(tick: tick), start = ContinuousClock.now
        #expect(ears.talk(true) && ears.talk(false) && ears.talk(true) && ears.talk(false))
        var frames = ears.frames.makeAsyncIterator(), silent = 20
        for _ in 0..<silent { #expect(await frames.next()?.samples.contains(0.5) == false) }
        ears.ended()
        let most = Int((ContinuousClock.now - start) / tick) + 2
        #expect(ears.talk(true))
        ears.hear(tone, rate: 16_000)
        while let frame = await frames.next(), !frame.samples.contains(0.5) { silent += 1 }
        #expect(silent <= most, "\(silent) of \(most)")
    }
}
