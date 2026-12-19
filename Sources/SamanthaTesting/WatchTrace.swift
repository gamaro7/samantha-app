import Foundation

public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(_ seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    public mutating func chance(_ odds: Double) -> Bool { odds > 0 && Double.random(in: 0..<1, using: &self) < odds }

    public mutating func within(_ range: ClosedRange<Double>) -> Double { Double.random(in: range, using: &self) }

    public mutating func pick<T>(_ options: [(Double, T)]) -> T {
        var roll = Double.random(in: 0..<options.reduce(0) { $0 + $1.0 }, using: &self)
        for (weight, option) in options {
            if roll < weight { return option }
            roll -= weight
        }
        return options[options.count - 1].1
    }
}

public struct WatchMix: Sendable {
    public var answer: ClosedRange<Double>?
    public var video: ClosedRange<Double>?
    public var after: Double

    public init(answer: ClosedRange<Double>? = nil, video: ClosedRange<Double>? = nil, after: Double = 300) {
        (self.answer, self.video, self.after) = (answer, video, after)
    }

    public static let realistic = WatchMix()

    public static let pauses: [(Double, ClosedRange<Double>)] = [(0.4, 2...5), (0.3, 5...12), (0.2, 12...25), (0.1, 25...40)]
    static let starts: [(Double, ClosedRange<Double>)] = [(0.6, 0.5...3), (0.3, 3...10), (0.1, 10...30)]
    static let answers: [(Double, ClosedRange<Double>)] = [(0.4, 30...120), (0.4, 120...300), (0.2, 300...600)]
    static let videos: [(Double, ClosedRange<Double>)] = [(0.4, 60...240), (0.4, 240...720), (0.2, 720...2_400)]
    static let holds: [(Double, ClosedRange<Double>)] = [(0.5, 5...60), (0.3, 60...300), (0.2, 300...900)]
}

public struct WatchTrace: Codable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case writer, asks, closed, quits, stamp, frozen, words, ended, autoplay, paused
        case flicker, statusEnd, stuckStop, silence, oddAds

        public static let breaking: [Kind] = [.flicker, .statusEnd, .stuckStop, .silence, .oddAds]

        public var isVideo: Bool { self == .ended || self == .autoplay || self == .paused || self == .oddAds }

        public var about: String {
            switch self {
            case .writer: "a bot writes for minutes, with pauses"
            case .asks: "it stops to ask “Run this command?”"
            case .closed: "its window is closed"
            case .quits: "the app quits"
            case .stamp: "it changes a little after finishing"
            case .frozen: "it stops answering for 3–20 s"
            case .words: "the user's words appear"
            case .ended: "a video ends"
            case .autoplay: "autoplay moves on to the next video"
            case .paused: "a video paused for good"
            case .flicker: "its working sign vanishes for 1–10 s at each pause while it still works"
            case .statusEnd: "its answer ends in a line that reads like status, such as “Adding tests…”"
            case .stuckStop: "it finishes but a Stop or Cancel button stays"
            case .silence: "it goes silent for 45–180 s, one to three times, half of them apps with no sign"
            case .oddAds: "its ads say only “Sponsored”, only “Skip ad”, or nothing, with only the time jumping"
            }
        }
    }

    public enum Expect: Sendable { case finish, asking, gone, nothing }

    public struct Frame: Codable, Sendable {
        public var at: Double
        public var state: WatchState

        public init(at: Double, state: WatchState) { (self.at, self.state) = (at, state) }
    }

    public var kind: Kind
    public var frames: [Frame]
    public var truth: Double?
    public var end: Double
    public var words: [String]
    public var app: String

    public init(kind: Kind, frames: [Frame], truth: Double?, end: Double, words: [String] = [], app: String = "") {
        (self.kind, self.frames, self.truth, self.end, self.words, self.app) = (kind, frames, truth, end, words, app)
    }

    public var expect: Expect {
        switch kind {
        case .asks: .asking
        case .closed, .quits: .gone
        case .paused: .nothing
        default: .finish
        }
    }

    public func reads() -> [WatchRead] { frames.map { WatchRead($0.state, words: words) } }

    public static func make(_ kind: Kind, seed: UInt64, mix: WatchMix = .realistic) -> WatchTrace {
        kind.isVideo ? video(kind, seed: seed, mix: mix) : writer(kind, seed: seed, mix: mix)
    }
}

extension WatchTrace {
    static let vocabulary = [
        "the", "settings", "page", "now", "loads", "faster", "I", "changed", "parser", "so", "it", "reads", "dates", "first", "then", "updated", "view", "model",
        "and", "added", "a", "check", "for", "empty", "values", "this", "keeps", "old", "files", "next", "step", "is", "to", "clean", "up", "names", "in",
        "list", "with", "one", "small", "fix", "more",
    ]
    static let statuses = ["Thinking…", "Searching the web…", "Running the tests…", "Reading files…"]
    static let endings = ["Adding tests…", "Nothing else to change…", "Coming next: the settings page…", "Pending your review..."]
    public static let words = ["tests", "pass"]

    public static var assumptions: [String] {
        let percent = { (weight: Double) in "\(Int((weight * 100).rounded()))%" }
        let pauses = WatchMix.pauses.map { "\(Int($0.1.lowerBound))–\(Int($0.1.upperBound)) s \(percent($0.0))" }.joined(separator: ", ")
        let apps = Writer.styles.map { "\($0.1.rawValue) \(percent($0.0))" }.joined(separator: ", ")
        return [
            "These traces are made up, not measured. What they assume:",
            "  pauses mid-answer: 55% of the gaps between bursts last 0.3–2 s, the rest \(pauses), so none is longer than \(Int(WatchMix.pauses.map(\.1.upperBound).max() ?? 0)) s",
            "  apps: \(apps). The sign shows exactly while the app works, in the words the rules look for: a “Stop” button, “✻ … (12s · esc to interrupt)”, “Thinking…” or “Generating…”",
            "  ads: every ad frame says “Ad · 0:12” or “Ad 1 of 2 · 0:12” and “Video will play after ad”, with “Skip ad” from its fifth second. 10% of videos end a second short",
            "  variants built to break the rules: " + Kind.breaking.map(\.about).joined(separator: "; "),
        ]
    }

    struct Writer {
        enum Style: String { case button = "Stop button", terminal = "terminal", text = "status text", silent = "no sign" }

        static let styles: [(Double, Style)] = [(0.55, .button), (0.25, .terminal), (0.1, .text), (0.1, .silent)]

        enum Change {
            case write(String), line(String), writing(Bool), says(String), tick(Int), finish([String]), ask(isTerminal: Bool, hidesSign: Bool), stamp(String)
            case freeze(Bool), hide(Bool), close, quit
        }

        let style: Style
        var lines: [String] = [], lineWords = 0, isWorking = true, isWriting = false, says = "", elapsed = 0, isFrozen = false, isHidden = false
        var extras: [String] = [], question: [String] = [], choices: [String] = [], stamp = ""
        var ending: WatchState?

        mutating func apply(_ change: Change) {
            switch change {
            case .write(let text):
                if lines.isEmpty || lineWords >= 14 { (lines, lineWords) = (lines + [text], 0) } else { lines[lines.count - 1] += " " + text }
                lineWords += text.split(separator: " ").count
            case .line(let text): (lines, lineWords) = (lines + [text], 14)
            case .writing(let isOn): isWriting = isOn
            case .says(let text): says = text
            case .tick(let second): elapsed = second
            case .finish(let buttons): (isWorking, isWriting, says, extras) = (false, false, "", buttons)
            case .ask(let isTerminal, let hidesSign):
                (isWriting, says, isWorking) = (false, "", !hidesSign)
                question = isTerminal ? ["Do you want to run npm test?", "❯ 1. Yes", "2. No"] : ["Run this command? npm test"]
                choices = isTerminal ? [] : ["Approve", "Deny"]
            case .stamp(let text): stamp = text
            case .freeze(let isOn): isFrozen = isOn
            case .hide(let isOn): isHidden = isOn
            case .close: ending = .closed
            case .quit: ending = .quit
            }
        }

        var state: WatchState {
            if let ending { return ending }
            if isFrozen { return .busy }
            var texts = ["You: build the settings page and run the tests"] + lines.suffix(12), buttons: [String] = []
            let shows = isWorking && !isHidden
            switch style {
            case .button:
                if shows { buttons.append("Stop") }
                if !says.isEmpty, !isHidden { texts.append(says) }
            case .terminal:
                if shows { texts.append("✻ \(isWriting ? "Writing…" : says.isEmpty ? "Thinking…" : says) (\(elapsed)s · esc to interrupt)") }
            case .text:
                if shows { texts.append(isWriting ? "Generating…" : "Thinking…") }
            case .silent: break
            }
            return .shown(WatchScreen(title: "Bot", texts: texts + question + (stamp.isEmpty ? [] : [stamp]), buttons: buttons + extras + choices))
        }
    }

    private static func writer(_ kind: Kind, seed: UInt64, mix: WatchMix) -> WatchTrace {
        var random = SeededRandom(seed)
        let style = kind == .silence && random.chance(0.5) ? Writer.Style.silent : random.pick(Writer.styles)
        let length = random.within(mix.answer ?? random.pick(WatchMix.answers))
        var changes: [(at: Double, change: Writer.Change)] = []
        var time = random.within(random.pick(WatchMix.starts))
        let begun = time
        while true {
            changes.append((time, .writing(true)))
            let burst = time + random.within(1...15)
            while time < burst {
                let text = (0..<Int.random(in: 1...6, using: &random)).map { _ in vocabulary.randomElement(using: &random)! }.joined(separator: " ")
                changes.append((time, .write(text)))
                time += random.within(0.15...0.35)
            }
            guard time < length else { break }
            changes.append((time, .writing(false)))
            if random.chance(0.55) {
                time += random.within(0.3...2)
                continue
            }
            let says = style == .button && random.chance(0.5) || style == .terminal && random.chance(0.6) ? statuses.randomElement(using: &random)! : ""
            changes.append((time, .says(says)))
            if kind == .flicker { changes += [(time, .hide(true)), (time + random.within(1...10), .hide(false))] }
            time += random.within(random.pick(WatchMix.pauses))
            changes.append((time, .says("")))
        }
        var truth = time
        if kind == .words {
            if random.chance(0.5) { changes.append((random.within(0.1...0.5) * time, .line("I will keep going until the tests pass."))) }
            changes.append((time, .line("All 12 tests pass.")))
            time += random.within(0.3...1)
        }
        if kind == .statusEnd { changes.append((time, .line(endings.randomElement(using: &random)!))) }
        let leftOver = kind == .stuckStop ? [random.chance(0.5) ? "Stop" : "Cancel"] : []
        changes.append((time, .finish(leftOver + (style == .button && random.chance(0.5) ? ["Copy", "Regenerate"] : []))))
        if kind == .silence {
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                let from = random.within(begun...max(begun, time - 1)), span = random.within(45...180)
                changes = changes.map { $0.at > from ? ($0.at + span, $0.change) : $0 }
                time += span
            }
        }
        if kind != .words { truth = time }
        if style == .terminal, time >= 1 { changes += (1...Int(time)).map { (Double($0), .tick($0)) } }
        var end = truth + mix.after
        switch kind {
        case .asks:
            let asked = max(begun + 1, random.within(0.2...0.8) * truth)
            changes = changes.filter { $0.at < asked } + [(asked, .ask(isTerminal: style == .terminal, hidesSign: style == .terminal || random.chance(0.5)))]
            (truth, end) = (asked, asked + mix.after)
        case .closed, .quits:
            let gone = random.within(begun...max(begun, truth))
            changes = changes.filter { $0.at < gone } + [(gone, kind == .closed ? .close : .quit)]
            (truth, end) = (gone, gone + min(60, mix.after))
        case .frozen:
            var frozen: [ClosedRange<Double>] = []
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                let from = random.within(0...truth), span = from...(from + random.within(3...20))
                if !frozen.contains(where: { $0.overlaps(span) }) { frozen.append(span) }
            }
            func thawed(_ at: Double) -> Double { frozen.first { $0.contains(at) && at < $0.upperBound }?.upperBound ?? at }
            changes = changes.map { (thawed($0.at), $0.change) } + frozen.flatMap { [($0.lowerBound, Writer.Change.freeze(true)), ($0.upperBound, .freeze(false))] }
            truth = thawed(truth)
            end = truth + mix.after
        case .stamp:
            if random.chance(0.5) {
                changes.append((truth + random.within(1...8), .stamp("Saved")))
            } else {
                changes += stride(from: 0, through: mix.after, by: 60).map { (truth + $0, .stamp($0 == 0 ? "just now" : "\(Int($0 / 60)) min ago")) }
            }
        default: break
        }
        let ordered = changes.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
        var model = Writer(style: style), frames = [Frame(at: 0, state: model.state)], index = 0
        while index < ordered.count, ordered[index].at <= end, model.ending == nil {
            let at = ordered[index].at
            while index < ordered.count, ordered[index].at == at {
                model.apply(ordered[index].change)
                index += 1
            }
            let state = model.state
            guard state != frames.last?.state else { continue }
            if at == frames.last?.at { frames[frames.count - 1].state = state } else { frames.append(Frame(at: at, state: state)) }
        }
        let shown = frames.last { $0.at <= truth }?.at ?? truth
        return WatchTrace(kind: kind, frames: frames, truth: shown, end: end, words: kind == .words ? words : [], app: style.rawValue)
    }
}

extension WatchTrace {
    static let titles = [
        "Sourdough at home", "The history of tea", "A tiny house tour", "Learning the piano", "A walk through the old town", "Rust in ten minutes",
        "How bridges stand", "Night sky for beginners",
    ]
    static let controls = ["Mute (m)", "Settings", "Full screen (f)"]

    public static func clock(_ seconds: Int) -> String {
        seconds >= 3_600
            ? String(format: "%d:%02d:%02d", seconds / 3_600, seconds / 60 % 60, seconds % 60) : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    enum AdLabel { case usual, sponsored, skip, bare }

    private static func video(_ kind: Kind, seed: UInt64, mix: WatchMix) -> WatchTrace {
        var random = SeededRandom(seed), frames: [Frame] = [], time = 0.0
        let names = titles.shuffled(using: &random), length = Int(random.within(mix.video ?? random.pick(WatchMix.videos)))
        let label = kind == .oddAds ? random.pick([(1, AdLabel.sponsored), (1, .skip), (1, .bare)]) : .usual
        func show(_ title: String, _ texts: [String], _ main: String, _ extra: [String] = [], isBusy: Bool = false, for seconds: Double = 1) {
            frames.append(Frame(at: time, state: .shown(WatchScreen(title: title, texts: texts, buttons: [main] + extra + controls, isBusy: isBusy))))
            time += seconds
        }
        func ads(_ title: String) {
            let count = random.chance(0.75) ? 1 : 2
            for number in 1...count {
                let seconds = random.chance(0.4) ? 6 : Int.random(in: 15...30, using: &random)
                for second in 0...seconds {
                    let left = clock(seconds - second), at = "\(clock(second)) / \(clock(seconds))"
                    let texts = switch label {
                    case .usual: [count == 1 ? "Ad · \(left)" : "Ad \(number) of \(count) · \(left)", "Video will play after ad", at]
                    case .sponsored: ["Sponsored", at]
                    case .skip, .bare: [at]
                    }
                    show(title, texts, "Pause (k)", second >= 5 && (label == .usual || label == .skip) ? ["Skip ad"] : [])
                }
            }
        }
        func play(_ title: String, _ seconds: Int) {
            for second in 0..<seconds { show(title, ["\(clock(second)) / \(clock(seconds + 120))"], "Pause (k)") }
        }
        if kind == .oddAds || random.chance(0.5) { ads(names[0]) }
        let stopsAt = kind == .paused || random.chance(0.3) ? Int(random.within(0.1...0.9) * Double(length)) : -1
        let midrolls = length > 480 && random.chance(0.5) ? Set((0..<Int.random(in: 1...2, using: &random)).map { _ in Int(random.within(0.2...0.8) * Double(length)) }) : []
        let stalls = random.chance(0.2) ? Set((0..<Int.random(in: 1...3, using: &random)).map { _ in Int.random(in: 1..<length, using: &random) }) : []
        for second in 0..<length {
            let shown = ["\(clock(second)) / \(clock(length))"]
            if second == stopsAt {
                guard kind != .paused else {
                    show(names[0], shown, "Play (k)", for: 0)
                    return WatchTrace(kind: kind, frames: frames, truth: nil, end: time + 4 * mix.after)
                }
                show(names[0], shown, "Play (k)", for: random.within(random.pick(WatchMix.holds)))
            }
            if midrolls.contains(second) { ads(names[0]) }
            if stalls.contains(second) { show(names[0], shown, "Pause (k)", isBusy: true, for: random.within(1...8)) }
            show(names[0], shown, "Pause (k)")
        }
        let truth = time, ending = ["\(clock(random.chance(0.1) ? length - 1 : length)) / \(clock(length))"]
        if kind == .autoplay, random.chance(0.4) {
            if random.chance(0.4) { ads(names[1]) }
            play(names[1], Int(mix.after) + 1)
            return WatchTrace(kind: kind, frames: frames, truth: truth, end: truth + mix.after)
        }
        show(names[0], ending, "Replay", for: kind == .autoplay ? 1 : 0)
        if kind == .autoplay {
            for left in stride(from: 5, through: 1, by: -1) { show(names[0], ending + ["Up next", names[1], "Next in \(left)"], "Replay", ["Cancel", "Play now"]) }
            if random.chance(0.4) { ads(names[1]) }
            play(names[1], Int(mix.after) + 1)
        }
        return WatchTrace(kind: kind, frames: frames, truth: truth, end: truth + mix.after)
    }
}
