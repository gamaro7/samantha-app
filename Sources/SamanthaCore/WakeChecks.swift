import Foundation

public struct NewVoice: Sendable {
    private static let rise: Float = 2
    private static let window = 63
    private static let newest = 8

    private var levels: [Float] = []
    private var last: Float = 0
    private var rest = 0

    public init() {}

    public mutating func add(_ samples: [Float]) -> Bool {
        let power = samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))
        let level = 10 * log10(max((power + last) / 2, 1e-9))
        last = power
        defer {
            levels.append(level)
            if levels.count > Self.window { levels.removeFirst() }
        }
        rest = max(rest - 1, 0)
        guard rest == 0, levels.count == Self.window, let loudest = levels.dropLast(Self.newest - 1).max(), level > loudest + Self.rise else { return false }
        rest = Self.newest + 1
        return true
    }
}

public struct WakeChecks: Sendable {
    private static let rate = 16_000
    private static let after = [0.5, 0.9, 1.4, 2.0].map { Int($0 * Double(rate)) }

    private struct Start {
        var from: Int
        var due: [Int]
    }
    private var starts: [Start] = []

    public init(voiceAt voice: Int, from: Int) { add(voiceAt: voice, from: from) }

    public mutating func add(voiceAt voice: Int, from: Int) { starts.append(Start(from: from, due: Self.after.map { voice + $0 })) }

    public mutating func next(at length: Int) -> Int? {
        guard let i = starts.lastIndex(where: { $0.due[0] <= length }) else { return nil }
        let from = starts[i].from
        starts[i].due.removeAll { $0 <= length }
        starts.removeAll { $0.due.isEmpty }
        return from
    }

    public mutating func drop(first count: Int) {
        starts = starts.compactMap { start in
            start.from < count ? nil : Start(from: start.from - count, due: start.due.map { $0 - count })
        }
    }
}
