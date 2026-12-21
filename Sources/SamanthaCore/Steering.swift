public struct Steering: Equatable, Sendable {
    enum Way: Equatable, Sendable { case to(Action.Direction), end(Action.Direction), across, back }
    enum Pace: Equatable, Sendable { case at(Int), times(Double) }

    var way: Way?
    var pace: Pace?
    var goal: Double?
    var isFollowUp = false

    var isOnlyAWay: Bool { way != nil && pace == nil && goal == nil }

    private var isTowards: Bool {
        switch way {
        case .to, .end: true
        default: false
        }
    }

    func glide(after last: Glide?) -> Glide? {
        guard last != nil || !isFollowUp else { return nil }
        let before = last?.direction ?? .down
        let direction: Action.Direction = switch way {
        case .to(let direction), .end(let direction): direction
        case .across: before.isAcross ? before : .right
        case .back: before.opposite
        case nil: goal != nil && !isFollowUp ? .down : before
        }
        let keepsGoal = way == nil && goal == nil && last?.goal != nil
        let speed = pace != nil || goal == nil && !keepsGoal ? speed(after: last, toItsGoal: keepsGoal) : keepsGoal ? last?.speed : nil
        return Glide(direction, speed: speed, goal: goal ?? (keepsGoal ? last?.goal : nil))
    }

    private func speed(after last: Glide?, toItsGoal: Bool) -> Int {
        let now = last?.speed ?? (toItsGoal ? Glide.Pace.fast : .steady).speed
        switch pace {
        case nil: return now
        case .times(let factor): return Self.changed(now, factor)
        case .at(let speed) where isFollowUp && speed <= Glide.Pace.slow.speed && now <= speed: return Self.changed(now, 1 / Self.usual)
        case .at(let speed) where isFollowUp && speed >= Glide.Pace.fast.speed && now >= speed: return Self.changed(now, Self.usual)
        case .at(let speed): return speed
        }
    }

    private static func changed(_ speed: Int, _ factor: Double) -> Int {
        min(max(Int((Double(speed) * factor).rounded()), Glide.speeds.lowerBound), Glide.speeds.upperBound)
    }

    private static let usual = 1.6, little = 1.25, lot = 2.5
}

extension Steering {
    private enum Part {
        case scroll, glide, go, make, again, filler, constant
        case way(Way), goal(Double), speed(Int), faster, slower, by(Double), times(Double)
    }

    static func parse(_ said: [String]) -> Steering? {
        guard said != ["left"], said != ["right"] else { return nil }
        var words = said[...], parts: [Part] = []
        while !words.isEmpty {
            guard let (part, count) = next(in: words) else { return nil }
            parts.append(part)
            words = words.dropFirst(count)
        }
        return steering(parts)
    }

    static func speed(saying words: [String]) -> Int? { if case .at(let speed)? = parse(words)?.pace { speed } else { nil } }

    private static func steering(_ parts: [Part]) -> Steering? {
        var steering = Steering(), isScroll = false, isGlide = false, isGo = false, needsPace = false, isAgain = false, isConstant = false
        var speed: Int?, turn: Double?, factor = usual
        for part in parts {
            switch part {
            case .scroll: isScroll = true
            case .glide: (isScroll, isGlide) = (true, true)
            case .go: isGo = true
            case .make: needsPace = true
            case .again: isAgain = true
            case .constant: isConstant = true
            case .filler: break
            case .way(let way): if !steering.isTowards || way != .back && way != .across { steering.way = way }
            case .goal(let share): steering.goal = share
            case .speed(let new): speed = min(speed ?? new, new)
            case .faster: turn = 1
            case .slower: turn = -1
            case .by(let amount): factor = amount
            case .times(let times): steering.pace = .times(times)
            }
        }
        if let turn { steering.pace = .times(turn > 0 ? factor : 1 / factor) } else if let speed { steering.pace = .at(speed) } else if isConstant, isScroll {
            steering.pace = .at(Glide.Pace.steady.speed)
        }
        let isAbsolute = if case .at? = steering.pace { steering.isTowards } else { steering.goal != nil }
        steering.isFollowUp = !isScroll && !(isGo && isAbsolute)
        if needsPace, steering.pace == nil { return nil }
        if isScroll, !isGlide, steering.pace == nil, steering.goal == nil, steering.way != .back { return nil }
        return isScroll || isAgain || steering != Steering(isFollowUp: true) ? steering : nil
    }

    private static func next(in words: ArraySlice<String>) -> (Part, Int)? {
        if let share = share(in: words) { return share }
        for count in stride(from: min(longest, words.count), to: 0, by: -1) {
            if let part = phrases[words.prefix(count).joined(separator: " ")] { return (part, count) }
        }
        return nil
    }

    private static func share(in words: ArraySlice<String>) -> (Part, Int)? {
        guard let first = words.first, ["to", "at"].contains(first), let end = words.prefix(6).firstIndex(where: { ["percent", "per"].contains($0) }),
            let share = Words.number(words[(words.startIndex + 1)..<end]), share <= 100
        else { return nil }
        let isSplit = words[end] == "per"
        guard !isSplit || words.dropFirst(end - words.startIndex + 1).first == "cent" else { return nil }
        return (.goal(Double(share)), end - words.startIndex + (isSplit ? 2 : 1))
    }

    private static let longest = phrases.keys.map { $0.split(separator: " ").count }.max() ?? 1

    private static let phrases: [String: Part] = {
        let things = ["page", "window", "document", "list", "screen", "site", "website", "web page", "webpage", "article", "text", "file", "view", "content", "chat", "conversation", "feed"]
        let bars = ["scroll bar", "scrollbar", "scroll", "scroller", "scrolling"]
        func each(_ openings: [String], _ endings: [String]) -> [String] { openings.flatMap { opening in endings.map { opening + $0 } } }
        let groups: [(Part, [String])] = [
            (.scroll, ["scroll", "scrolling", "scroll it", "scroll through"] + each(["drag ", "move ", "pull ", "set ", "put ", "push ", "slide "], each(["the ", ""], bars))),
            (.glide, ["glide", "gliding", "autoscroll", "auto scroll", "auto scrolling", "autoscrolling"]
                + each(["start ", "begin ", "keep ", "keep on ", "continue ", "resume ", "go on ", "carry on "], ["scrolling", "gliding", "auto scrolling", "the scrolling", "the scroll"])
                + each(["start to ", "begin to ", "continue to "], ["scroll", "glide"])),
            (.go, ["go", "going"]),
            (.make, ["make it", "do it", "do that", "make that"]),
            (.again, SpokenControl.goingOn + ["resume", "resume it", "unpause", "start again", "go again", "go ahead", "keep it going", "keep moving"]),
            (.filler, ["the", "it", "and", "or", "again", "from here", "from there", "let's", "please", "now", "just", "for me"] + each(["", "of ", "on ", "in ", "through ", "across "], each(["the ", "this ", "my "], things))),
            (.constant, ["steadily", "constantly", "continuously", "evenly", "normally", "automatically", "nonstop", "non stop", "without stopping", "on its own", "by itself", "steady"]
                + each(["at a ", "at ", "with a "], each(["constant ", "steady ", "normal ", "even ", "medium ", "moderate ", "regular ", "consistent "], ["pace", "speed", "rate"]))),
            (.way(.to(.down)), ["down", "downward", "downwards"]),
            (.way(.to(.up)), ["up", "upward", "upwards"]),
            (.way(.end(.down)), ["to the bottom", "to the very bottom", "to bottom", "to the end", "to the very end", "all the way down", "all the way to the bottom", "all the way to the end",
                "from top to bottom", "top to bottom", "from the top to the bottom", "from start to end"]),
            (.way(.end(.up)), ["to the top", "to the very top", "to top", "to the start", "to the beginning", "all the way up", "all the way to the top",
                "from bottom to top", "bottom to top", "from the bottom to the top"]),
            (.way(.to(.left)), ["left", "leftward", "leftwards", "to the left", "to the far left", "all the way left", "all the way to the left", "from right to left", "right to left"]),
            (.way(.to(.right)), ["right", "rightward", "rightwards", "to the right", "to the far right", "all the way right", "all the way to the right", "from left to right", "left to right"]),
            (.way(.across), ["sideways", "horizontally", "across", "side to side"]),
            (.way(.back), ["back", "backward", "backwards", "reverse", "the other way", "the other way around", "the opposite way", "in reverse", "in the other direction", "in the opposite direction", "the other direction", "the opposite direction"]),
            (.goal(50), ["halfway", "half way", "midway", "to halfway", "to half way", "to half", "to midway", "half of the way", "to the halfway point"] + each(["to the ", "in the "], ["middle", "center", "centre"])),
            (.goal(25), ["a quarter of the way", "one quarter of the way", "a quarter way"]),
            (.goal(100.0 / 3), ["a third of the way", "one third of the way"]),
            (.goal(200.0 / 3), ["two thirds of the way"]),
            (.goal(75), ["three quarters of the way"]),
            (.speed(Glide.Pace.slow.speed / 2), each(["very ", "very very ", "really ", "super ", "extremely ", "ever so ", "so "], ["slow", "slowly", "gently", "smoothly", "softly"]) + ["as slowly as possible", "as slow as possible", "as slowly as you can", "as slow as you can", "at a snail's pace"]),
            (.speed(Glide.Pace.slow.speed), ["slow", "slowly", "gently", "gentle", "smoothly", "smooth", "softly", "soft", "calmly", "calm", "gradually", "lightly", "leisurely", "easy", "nice and slow", "nice and slowly", "nice and easy",
                "slow and steady", "bit by bit", "little by little", "in slow motion", "at reading speed", "at a reading speed", "at a reading pace"]
                + each(["at a ", "at ", "with a "], each(["slow ", "low ", "gentle ", "calm ", "smooth ", "slow and steady ", "slow steady ", "slow constant ", "slow and constant "], ["pace", "speed", "rate"]))),
            (.speed(Glide.Pace.fast.speed), ["fast", "quick", "quickly", "rapidly", "swiftly"] + each(["at a ", "at "], each(["fast ", "high ", "quick ", "rapid "], ["pace", "speed", "rate"]))),
            (.speed(Glide.Pace.fast.speed * 5 / 2), each(["very ", "really ", "super "], ["fast", "quickly", "quick"]) + ["at full speed", "at top speed", "as fast as you can", "as fast as possible"]),
            (.faster, ["faster", "quicker", "more quickly", "more rapidly", "speed up", "speed it up", "speed up the scroll", "speed up the scrolling", "pick up the pace", "pick it up", "pick up speed", "hurry up", "hurry", "less slow", "less slowly",
                "at a faster pace", "at a faster speed", "too slow", "it's too slow", "that's too slow", "not so slow", "not that slow"]
                + each(["increase ", "raise ", "turn up ", "bump up "], each(["the ", ""], ["speed", "pace", "scrolling speed", "scroll speed"])) + ["turn the speed up"]),
            (.slower, ["slower", "more slowly", "slow down", "slow it down", "slow down the scroll", "slow down the scrolling", "smoother", "more smoothly", "gentler", "more gently", "softer", "more softly", "calmer", "easier", "slow up",
                "take it slow", "take it slower", "take it slowly", "take it easy", "ease up", "ease off", "less fast", "less quickly", "at a slower pace", "at a slower speed", "too fast", "it's too fast", "that's too fast", "not so fast", "not that fast", "not too fast"]
                + each(["decrease ", "reduce ", "lower ", "turn down ", "drop "], each(["the ", ""], ["speed", "pace", "scrolling speed", "scroll speed"])) + ["turn the speed down"]),
            (.by(little), ["a bit", "a little", "a little bit", "a tiny bit", "a tad", "a touch", "slightly", "just a bit", "just a little", "just a little bit", "somewhat", "a tiny bit more", "a bit more", "a little more"]),
            (.by(lot), ["much", "a lot", "way", "far", "lots", "loads", "a whole lot", "considerably", "significantly", "a lot more", "much more"]),
            (.by(usual), ["even", "still", "some more", "even more"]),
            (.times(2), ["twice as fast", "two times faster", "double the speed", "double speed", "at double speed", "at double the speed", "at twice the speed", "twice the speed"]),
            (.times(0.5), ["half as fast", "twice as slow", "two times slower", "half the speed", "half speed", "at half speed", "at half the speed", "halve the speed"]),
        ]
        return Dictionary(groups.flatMap { part, phrases in phrases.map { ($0, part) } }) { first, _ in first }
    }()

    static let words = ["scrolling", "slow", "slowly", "slower", "fast", "faster", "quickly", "quicker", "gently", "smoothly", "smoother", "continue", "resume"]

    static func pauses(_ said: [String]) -> Bool {
        let words = said.drop { ["okay", "ok", "oh", "and", "now", "so", "please", "just", "alright"].contains($0) }
        return pausing.contains((words.last == "please" ? words.dropLast() : words).joined(separator: " "))
    }

    private static let pausing = Set(SpokenControl.stopping + [
        "pause", "pause it", "pause that", "pause there", "pause here", "pause scrolling", "pause the scroll", "pause the scrolling", "hold", "hold on", "hold on a second", "hold on a sec", "hold on a moment",
        "hold it", "hold it there", "hold there", "wait", "wait there", "wait a second", "wait a sec", "wait a minute", "wait a moment", "one moment", "one second", "just a second", "just a moment",
        "freeze", "freeze there", "halt", "right there", "right here", "there", "here", "that's it", "that's good", "that's far enough", "far enough", "whoa", "stop the scroll", "stop moving",
    ])
}
