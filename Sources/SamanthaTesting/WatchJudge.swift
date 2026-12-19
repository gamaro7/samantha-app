import Foundation

public enum WatchVerdict: Hashable, Sendable {
    case waiting
    case finished
    case asking(String)
    case gone
}

public enum WatchRule: Hashable, Sendable, CustomStringConvertible {
    case quiet(Double)
    case quietIdle(Double)
    case signAware(Double, otherwise: Double)
    case capped(Double, after: Double)
    case player(Player)
    case words(settled: Bool)

    public enum Player: String, Hashable, Sendable, CaseIterable {
        case replay, clock, title, all, unguarded, replayOrTitle
    }

    public static let settle = 3.0, unsigned = 45.0

    public var description: String {
        switch self {
        case .quiet(let quiet): "(a) quiet \(Int(quiet)) s"
        case .quietIdle(let quiet): "(b) quiet \(Int(quiet)) s, no working sign"
        case .signAware(let quiet, let otherwise): "(b+) sign seen: (b) \(Int(quiet)) s, else quiet \(Int(otherwise)) s"
        case .capped(let quiet, let after): "(b+cap) as (b+) \(Int(quiet)) s/\(Int(after)) s, and quiet \(Int(after)) s even with a sign"
        case .player(.replay): "(d) Replay shown, not in an ad"
        case .player(.clock): "(d) time reaches length, not in an ad"
        case .player(.title): "(d) title changes"
        case .player(.all): "(d) any of the three"
        case .player(.unguarded): "(d) any of the three, ads not excluded"
        case .player(.replayOrTitle): "(d) Replay or a new title, no clock"
        case .words(let settled): settled ? "(e) words, then finished as (b+) 3 s/45 s" : "(e) words appear"
        }
    }
}

public struct WatchJudge: Sendable {
    public let rule: WatchRule
    private var start: WatchLook?
    private var last = 0, changed = 0.0, seen = 0.0, sawSign = false

    public init(_ rule: WatchRule) { self.rule = rule }

    public mutating func see(_ read: WatchRead, at time: Double) -> WatchVerdict {
        seen = time
        guard case .shown(let look) = read else {
            guard case .busy = read else { return .gone }
            changed = time
            return .waiting
        }
        guard let start else {
            start = look
            (last, changed, sawSign) = (look.fingerprint, time, look.isWorking)
            return isFinished(look, since: look, at: time) ? .finished : .waiting
        }
        if let question = look.question, question != start.question { return .asking(question) }
        if look.fingerprint != last { (last, changed) = (look.fingerprint, time) }
        sawSign = sawSign || look.isWorking
        return isFinished(look, since: start, at: time) ? .finished : .waiting
    }

    public var wake: Double? {
        let times = switch rule {
        case .quiet(let quiet), .quietIdle(let quiet): [changed + quiet]
        case .signAware(let quiet, let otherwise): [changed + (sawSign ? quiet : otherwise)]
        case .capped(let quiet, let after): [changed + quiet, changed + after]
        case .words(settled: true): [changed + (sawSign ? WatchRule.settle : WatchRule.unsigned)]
        case .player, .words: [Double]()
        }
        return times.filter { $0 > seen }.min()
    }

    private func isFinished(_ look: WatchLook, since start: WatchLook, at time: Double) -> Bool {
        let quiet = time - changed + 1e-9, player = look.player
        let moved = !start.title.isEmpty && !look.title.isEmpty && look.title != start.title
        let ended = player.hasReplay || player.isAtEnd
        switch rule {
        case .quiet(let wait): return quiet >= wait
        case .quietIdle(let wait): return !look.isWorking && quiet >= wait
        case .signAware(let wait, let otherwise): return sawSign ? !look.isWorking && quiet >= wait : quiet >= otherwise
        case .capped(let wait, let after): return quiet >= after || sawSign && !look.isWorking && quiet >= wait
        case .player(.replay): return player.hasReplay && !player.isAd
        case .player(.clock): return player.isAtEnd && !player.isAd
        case .player(.title): return moved
        case .player(.all): return ended && !player.isAd || moved
        case .player(.unguarded): return ended || moved
        case .player(.replayOrTitle): return player.hasReplay && !player.isAd || moved
        case .words(let settled):
            return look.mentions > start.mentions && (!settled || (sawSign ? !look.isWorking && quiet >= WatchRule.settle : quiet >= WatchRule.unsigned))
        }
    }
}

public enum WatchReading: Hashable, Sendable, CustomStringConvertible {
    case every(Double)
    case told(lost: Double, net: Double?)

    public static let delay = 0.02, gather = 0.25

    public var description: String {
        switch self {
        case .every(let gap): "poll every \(gap.formatted()) s"
        case .told(let lost, let net):
            "notifications" + (lost >= 1 ? ", none arrive" : lost > 0 ? ", \(Int(lost * 100))% lost" : "") + (net.map { ", poll every \(Int($0)) s" } ?? "")
        }
    }
}

public struct WatchRun: Sendable {
    public var verdict: WatchVerdict = .waiting
    public var at: Double?
    public var reads = 0
    public var span = 0.0

    public init(verdict: WatchVerdict = .waiting, at: Double? = nil, reads: Int = 0, span: Double = 0) {
        (self.verdict, self.at, self.reads, self.span) = (verdict, at, reads, span)
    }
}

extension WatchTrace {
    public func replay(_ rule: WatchRule, _ reading: WatchReading, _ reads: [WatchRead], seed: UInt64) -> WatchRun {
        var judge = WatchJudge(rule), random = SeededRandom(seed), shown = 0, run = WatchRun()
        func look(at time: Double) -> Bool {
            while shown + 1 < frames.count, frames[shown + 1].at <= time { shown += 1 }
            run.reads += 1
            let verdict = judge.see(reads[shown], at: time)
            guard verdict != .waiting else { return false }
            (run.verdict, run.at) = (verdict, time)
            return true
        }
        switch reading {
        case .every(let gap):
            var time = 0.0
            while time <= end, !look(at: time) { time += gap }
        case .told(let lost, let net):
            let heard = frames.indices.map { _ in !random.chance(lost) }
            var time = 0.0, next = 1, isDone = look(at: 0)
            while !isDone {
                while next < frames.count, frames[next].at <= time || !heard[next] { next += 1 }
                var soonest = next < frames.count ? frames[next].at + WatchReading.delay + WatchReading.gather : .infinity
                if let wake = judge.wake, wake > time { soonest = min(soonest, wake) }
                if let net { soonest = min(soonest, time + net) }
                guard soonest <= end else { break }
                time = soonest
                isDone = look(at: time)
            }
        }
        run.span = run.at ?? end
        return run
    }
}

public struct WatchTally: Sendable {
    public var runs = 0, right = 0, falseFinishes = 0, wrong = 0, missed = 0, reads = 0
    public var minutes = 0.0
    public var delays: [Double] = []
    public var causes: [String: Int] = [:]

    public init() {}

    public var readsPerMinute: Double { minutes > 0 ? Double(reads) / minutes : 0 }

    public mutating func add(_ run: WatchRun, _ trace: WatchTrace, _ reads: [WatchRead]) {
        runs += 1
        self.reads += run.reads
        minutes += run.span / 60
        switch (trace.expect, run.verdict) {
        case (.nothing, .waiting): right += 1
        case (_, .waiting): missed += 1
        case (.finish, .finished), (.asking, .asking), (.gone, .gone):
            if let at = run.at, let truth = trace.truth, at >= truth {
                right += 1
                delays.append(at - truth)
            } else {
                falseFinishes += 1
                causes[cause(run, trace, reads), default: 0] += 1
            }
        case (_, .finished):
            falseFinishes += 1
            causes[cause(run, trace, reads), default: 0] += 1
        default: wrong += 1
        }
    }

    private func cause(_ run: WatchRun, _ trace: WatchTrace, _ reads: [WatchRead]) -> String {
        let at = run.at ?? 0
        let look = trace.frames.lastIndex { $0.at <= at }.flatMap { reads[$0].look }
        if look?.player.isAd == true { return "in an ad" }
        if look?.player.isPaused == true { return "while paused" }
        if look?.player.isAtEnd == true { return "a clock at its length, with no ad label" }
        switch trace.expect {
        case .asking where at >= trace.truth ?? 0: return "on the question"
        case .nothing: return "with nothing to notice"
        default: return trace.kind.isVideo ? "mid-video" : "in a pause, \(trace.app.isEmpty ? "unknown app" : trace.app)"
        }
    }

    public mutating func merge(_ other: WatchTally) {
        (runs, right, falseFinishes, wrong, missed, reads) = (
            runs + other.runs, right + other.right, falseFinishes + other.falseFinishes, wrong + other.wrong, missed + other.missed, reads + other.reads
        )
        minutes += other.minutes
        delays += other.delays
        causes.merge(other.causes, uniquingKeysWith: +)
    }
}

public enum WatchMatrix {
    public struct Key: Hashable, Sendable {
        public let kind: WatchTrace.Kind
        public let app: String
        public let rule: WatchRule
        public let reading: WatchReading
    }

    public static func run(
        kinds: [WatchTrace.Kind], runs: Int, seed: UInt64, rules: [WatchRule], readings: [WatchReading], mix: WatchMix = .realistic
    ) async -> [Key: WatchTally] {
        let pieces = max(1, min(runs, 8))
        return await withTaskGroup(of: [Key: WatchTally].self) { group in
            for kind in kinds {
                for piece in 0..<pieces {
                    group.addTask {
                        let traces = stride(from: piece, to: runs, by: pieces).lazy.map { WatchTrace.make(kind, seed: traceSeed(seed, kind, $0), mix: mix) }
                        return replay(traces, rules: rules, readings: readings)
                    }
                }
            }
            var all: [Key: WatchTally] = [:]
            for await part in group { all.merge(part) { var merged = $0; merged.merge($1); return merged } }
            return all
        }
    }

    public static func replay(_ traces: some Sequence<WatchTrace>, rules: [WatchRule], readings: [WatchReading]) -> [Key: WatchTally] {
        var all: [Key: WatchTally] = [:]
        for trace in traces {
            let reads = trace.reads()
            for rule in rules {
                for (readingIndex, reading) in readings.enumerated() {
                    let seed = trace.end.bitPattern &+ UInt64(trace.frames.count) &* 977 &+ UInt64(readingIndex)
                    all[Key(kind: trace.kind, app: trace.app, rule: rule, reading: reading), default: WatchTally()].add(trace.replay(rule, reading, reads, seed: seed), trace, reads)
                }
            }
        }
        return all
    }

    static func traceSeed(_ seed: UInt64, _ kind: WatchTrace.Kind, _ run: Int) -> UInt64 {
        seed &* 1_000_003 &+ UInt64(WatchTrace.Kind.allCases.firstIndex(of: kind) ?? 0) &* 7_919 &+ UInt64(run)
    }
}
