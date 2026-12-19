import Testing
@testable import SamanthaTesting

@Suite struct WatchTests {
    private func trace(_ kind: WatchTrace.Kind, _ moments: [(Double, WatchState)], truth: Double?, end: Double = 600, words: [String] = []) -> WatchTrace {
        WatchTrace(kind: kind, frames: moments.map { WatchTrace.Frame(at: $0.0, state: $0.1) }, truth: truth, end: end, words: words)
    }

    private func run(_ trace: WatchTrace, _ rule: WatchRule, _ reading: WatchReading = .every(1)) -> WatchRun {
        trace.replay(rule, reading, trace.reads(), seed: 1)
    }

    private func bot(_ texts: String..., buttons: [String] = ["Stop"]) -> WatchState { .shown(WatchScreen(title: "Bot", texts: texts, buttons: buttons)) }

    private func player(_ time: String, _ main: String = "Pause (k)", title: String = "Tea", ad: String? = nil) -> WatchState {
        .shown(WatchScreen(title: title, texts: (ad.map { [$0, "Video will play after ad"] } ?? []) + [time], buttons: [main, "Mute (m)"] + (ad == nil ? [] : ["Skip ad"])))
    }

    @Test func aPauseShorterThanTheQuietTimeIsNotAFinish() {
        let answer = trace(.writer, [(0, bot("a", buttons: [])), (1, bot("a b", buttons: [])), (5, bot("a b c", buttons: [])), (6, bot("a b c d", buttons: []))], truth: 6)
        let found = run(answer, .quiet(5))
        #expect(found.verdict == .finished)
        #expect((11...12).contains(found.at ?? 0))
        #expect(run(answer, .quiet(3)).at == 4)
    }

    @Test func aLongPauseWithStopShowingIsNotAFinish() {
        let answer = trace(.writer, [(0, bot("a")), (2, bot("a b")), (32, bot("a b c")), (40, bot("a b c d", buttons: ["Copy"]))], truth: 40)
        #expect(run(answer, .quiet(20)).at == 22)
        let found = run(answer, .quietIdle(5))
        #expect(found.verdict == .finished)
        #expect((45...46).contains(found.at ?? 0))
        #expect(run(answer, .signAware(3, otherwise: 60)).at == 43)
    }

    @Test func anAppWithNoSignWaitsTheLongQuiet() {
        let answer = trace(.writer, [(0, bot("a", buttons: [])), (2, bot("a b", buttons: [])), (32, bot("a b c", buttons: []))], truth: 32)
        #expect(run(answer, .quietIdle(5)).at == 7)
        #expect(run(answer, .signAware(3, otherwise: 45)).at == 77)
    }

    @Test func workingSigns() {
        let working: [WatchScreen] = [
            WatchScreen(buttons: ["Stop"]), WatchScreen(buttons: ["Stop generating"]), WatchScreen(buttons: ["Cancel"]),
            WatchScreen(texts: ["Done so far", "✻ Thinking… (12s · esc to interrupt)"]), WatchScreen(texts: ["Searching the web…"]), WatchScreen(isBusy: true),
        ]
        for screen in working { #expect(WatchLook(screen).isWorking, "\(screen)") }
        let idle: [WatchScreen] = [WatchScreen(texts: ["The tests are running fine"], buttons: ["Copy", "Regenerate"]), WatchScreen(texts: ["And so on..."])]
        for screen in idle { #expect(!WatchLook(screen).isWorking, "\(screen)") }
    }

    @Test func aQuestionIsReportedAndNeverCountedAsTheEnd() {
        let buttons = trace(.asks, [(0, bot("a")), (2, bot("a b")), (4, .shown(WatchScreen(title: "Bot", texts: ["a b", "Run this command? npm test"], buttons: ["Approve", "Deny"])))], truth: 4)
        for rule in [WatchRule.quiet(3), .quietIdle(3), .signAware(3, otherwise: 45)] { #expect(run(buttons, rule).verdict == .asking("Run this command? npm test")) }
        let terminal = trace(.asks, [(0, bot("a", buttons: [])), (4, .shown(WatchScreen(texts: ["a", "Do you want to run npm test?", "❯ 1. Yes", "2. No"])))], truth: 4)
        #expect(run(terminal, .quietIdle(5)).verdict == .asking("Do you want to run npm test?"))
        #expect(run(terminal, .quietIdle(5)).at == 4)
    }

    @Test func aClosedWindowIsGoneAndAFrozenAppIsNot() {
        let frozen = trace(.frozen, [(0, bot("a")), (2, .busy), (14, bot("a", buttons: []))], truth: 14)
        let found = run(frozen, .quiet(3))
        #expect(found.verdict == .finished)
        #expect((17...18).contains(found.at ?? 0))
        let closed = trace(.closed, [(0, bot("a")), (5, .closed)], truth: 5)
        #expect(run(closed, .quietIdle(5)).verdict == .gone)
        #expect(run(trace(.quits, [(0, bot("a")), (5, .quit)], truth: 5), .quiet(20)).verdict == .gone)
    }

    @Test func theClockIsReadWholeOrSplit() {
        #expect(WatchLook.player(in: WatchScreen(texts: ["1:23 / 4:56"])) == WatchLook.Player(at: 83, length: 296))
        #expect(WatchLook.player(in: WatchScreen(texts: ["1:23", "/", "1:02:03"])) == WatchLook.Player(at: 83, length: 3_723))
        #expect(WatchLook.player(in: WatchScreen(texts: ["12/40 files"])).at == nil)
        #expect(WatchLook.player(in: WatchScreen(texts: ["Ad · 0:12", "0:03 / 0:15"])).isAd)
        #expect(WatchLook.player(in: WatchScreen(buttons: ["Play (k)"])).isPaused)
    }

    @Test func anAdReachingItsLengthIsNotTheEnd() {
        let video = trace(.ended, [
            (0, player("0:14 / 0:15", ad: "Ad · 0:01")), (1, player("0:15 / 0:15", ad: "Ad · 0:00")), (2, player("0:00 / 3:00")), (3, player("0:01 / 3:00")),
            (182, player("3:00 / 3:00", "Replay")),
        ], truth: 182)
        for kind in [WatchRule.Player.all, .clock, .replay] { #expect(run(video, .player(kind)).at == 182, "\(kind)") }
        let unguarded = run(video, .player(.unguarded))
        #expect(unguarded.verdict == .finished)
        #expect(unguarded.at == 1)
    }

    @Test func autoplayToANewTitleEndsTheWatchedVideo() {
        let video = trace(.autoplay, [(0, player("2:58 / 3:00")), (1, player("2:59 / 3:00")), (2, player("0:00 / 4:10", title: "Bread")), (3, player("0:01 / 4:10", title: "Bread"))], truth: 2)
        #expect(run(video, .player(.all)).at == 2)
        #expect(run(video, .player(.title)).at == 2)
        #expect(run(video, .player(.replay)).verdict == .waiting)
    }

    @Test func aPausedVideoIsNotFinished() {
        let video = trace(.paused, [(0, player("0:10 / 3:00")), (1, player("0:11 / 3:00")), (2, player("0:11 / 3:00", "Play (k)"))], truth: nil, end: 1_200)
        #expect(run(video, .player(.all)).verdict == .waiting)
        #expect(run(video, .quiet(20)).at == 22)
        var tally = WatchTally()
        tally.add(run(video, .quiet(20)), video, video.reads())
        #expect(tally.falseFinishes == 1)
        #expect(tally.causes == ["while paused": 1])
    }

    @Test func wordsCountOnlyWhenTheyAreNew() {
        let words = WatchTrace.words
        let answer = trace(.words, [
            (0, bot("Last time the tests pass")), (2, bot("Last time the tests pass", "running")), (10, bot("Last time the tests pass", "running", "All 12 tests pass.")),
            (11, bot("Last time the tests pass", "running", "All 12 tests pass.", buttons: [])),
        ], truth: 10, words: words)
        #expect(run(answer, .words(settled: false)).at == 10)
        #expect(run(answer, .words(settled: true)).at == 14)
    }

    @Test func lostNotificationsAreCaughtByTheSlowPoll() {
        let video = trace(.ended, [(0, player("2:58 / 3:00")), (1, player("2:59 / 3:00")), (2, player("3:00 / 3:00", "Replay"))], truth: 2, end: 120)
        let told = run(video, .player(.all), .told(lost: 0, net: nil))
        #expect(told.at == 2 + WatchReading.delay + WatchReading.gather)
        #expect(told.reads == 3)
        #expect(run(video, .player(.all), .told(lost: 1, net: nil)).verdict == .waiting)
        #expect(run(video, .player(.all), .told(lost: 1, net: 10)).at == 10)
        let answer = trace(.writer, [(0, bot("a")), (3, bot("a b", buttons: []))], truth: 3, end: 120)
        #expect(run(answer, .quietIdle(5), .told(lost: 1, net: nil)).at == 10)
    }

    @Test func aSignThatVanishesInAPauseFoolsTheSignRules() {
        let answer = trace(.flicker, [(0, bot("a")), (2, bot("a b")), (4, bot("a b", buttons: [])), (12, bot("a b c")), (20, bot("a b c d", buttons: []))], truth: 20)
        #expect(run(answer, .signAware(3, otherwise: 45)).at == 7)
        #expect(run(answer, .quietIdle(10)).at == 30)
    }

    @Test func aLastLineThatReadsLikeStatusOrALeftOverStopKeepsTheSignRulesWaiting() {
        for last in [bot("a b", "Adding tests…", buttons: []), bot("a b c", buttons: ["Stop"]), bot("a b c", buttons: ["Copy", "Cancel"])] {
            let answer = trace(.statusEnd, [(0, bot("a")), (2, bot("a b")), (5, last)], truth: 5)
            #expect(run(answer, .signAware(3, otherwise: 45)).verdict == .waiting, "\(last)")
            #expect(run(answer, .capped(3, after: 45)).at == 50, "\(last)")
            #expect(run(answer, .quiet(20)).at == 25, "\(last)")
        }
    }

    @Test func aLongSilenceLooksFinishedToAnAppWithNoSignAndToTheCap() {
        let silent = trace(.silence, [(0, bot("a", buttons: [])), (2, bot("a b", buttons: [])), (100, bot("a b c", buttons: []))], truth: 100)
        #expect(run(silent, .signAware(3, otherwise: 45)).at == 47)
        let stop = trace(.silence, [(0, bot("a")), (2, bot("a b")), (100, bot("a b c", buttons: []))], truth: 100)
        #expect(run(stop, .signAware(3, otherwise: 45)).at == 103)
        #expect(run(stop, .capped(3, after: 45)).at == 47)
    }

    @Test func anAdWithNoLabelEndsLikeAVideoForTheClockOnly() {
        let bare = { (time: String, main: String) in WatchState.shown(WatchScreen(title: "Tea", texts: [time], buttons: [main])) }
        let video = trace(.oddAds, [(0, bare("0:14 / 0:15", "Pause (k)")), (1, bare("0:15 / 0:15", "Pause (k)")), (2, bare("0:00 / 3:00", "Pause (k)")), (182, bare("3:00 / 3:00", "Replay"))], truth: 182)
        #expect(run(video, .player(.all)).at == 1)
        #expect(run(video, .player(.clock)).at == 1)
        #expect(run(video, .player(.replay)).at == 182)
        #expect(run(video, .player(.replayOrTitle)).at == 182)
        #expect(WatchLook.player(in: WatchScreen(texts: ["Sponsored", "0:15 / 0:15"])).isAd)
        #expect(WatchLook.player(in: WatchScreen(texts: ["0:15 / 0:15"], buttons: ["Skip ad"])).isAd)
    }

    @Test func theVariantsBuiltToBreakTheRulesDoWhatTheySay() {
        func made(_ kind: WatchTrace.Kind) -> [WatchTrace] { (0..<60).map { WatchTrace.make(kind, seed: UInt64($0)) } }
        func working(_ trace: WatchTrace) -> [Bool] { trace.frames.filter { $0.at <= trace.truth! }.map { WatchRead($0.state, words: []).look?.isWorking ?? true } }
        let signed = made(.flicker).filter { $0.app != "no sign" }
        let vanished = signed.filter { trace in working(trace).drop { !$0 }.contains(false) }
        #expect(vanished.count * 10 >= signed.count * 8)
        for kind in [WatchTrace.Kind.statusEnd, .stuckStop] {
            for trace in made(kind) { #expect(trace.reads().last?.look?.isWorking == true, "\(kind)") }
        }
        for trace in made(.silence) where trace.app == "no sign" {
            let times = trace.frames.filter { $0.at <= trace.truth! }.map(\.at)
            #expect(zip(times, times.dropFirst()).contains { $1 - $0 >= 45 })
        }
        let unlabelled = made(.oddAds).filter { trace in
            trace.frames.contains { frame in frame.at < trace.truth! && WatchRead(frame.state, words: []).look.map { $0.player.isAtEnd && !$0.player.isAd } == true }
        }
        #expect((10...30).contains(unlabelled.count))
    }

    @Test func generatedRunsAreRepeatableAndFollowTheMix() {
        for kind in WatchTrace.Kind.allCases {
            let one = WatchTrace.make(kind, seed: 42), two = WatchTrace.make(kind, seed: 42)
            #expect(one.frames.map(\.at) == two.frames.map(\.at), "\(kind)")
            #expect(one.frames.map(\.state) == two.frames.map(\.state), "\(kind)")
            #expect((one.truth == nil) == (kind == .paused), "\(kind)")
            #expect(one.frames.map(\.at) == one.frames.map(\.at).sorted(), "\(kind)")
            #expect(one.end > (one.truth ?? 0), "\(kind)")
        }
        var longest = 0.0
        for seed in 0..<200 {
            let answer = WatchTrace.make(.writer, seed: UInt64(seed))
            let working = answer.frames.filter { $0.at <= answer.truth! }.map(\.at)
            longest = max(longest, zip(working, working.dropFirst()).map { $1 - $0 }.max() ?? 0)
        }
        #expect((25...41).contains(longest))
    }
}
