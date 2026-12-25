import SamanthaCore
import Synchronization

public final class PhoneEars: Sendable {
    public let frames: AsyncStream<AudioEngine.Frame>
    private let send: AsyncStream<AudioEngine.Frame>.Continuation
    private let line = Mutex(Line())
    private let tick: Duration

    private struct Line {
        var isMacClosed = false
        var isTalking = false
        var isEnding = false
        var turn = 0
        var rate = 0
        var resampler: Resampler?
        var waiting: [Float] = []

        var place: UserRequest.Place? { isTalking || isEnding ? .phone : isMacClosed ? nil : .mac }
    }

    private static let rate = Int(AudioEngine.listeningRate), size = VoiceDetector.frameSamples
    private static let silence = [Float](repeating: 0, count: size)
    private static let browserRates = 8_000...192_000

    public init(tick: Duration = .milliseconds(32)) {
        (frames, send) = AsyncStream.makeStream()
        self.tick = tick
    }

    public var place: UserRequest.Place? { line.withLock { $0.place } }

    public func placed(_ event: HearingEvent) -> (event: HearingEvent, place: UserRequest.Place)? {
        if let place { return (event, place) }
        switch event {
        case .finished, .nothing: return (.nothing, .mac)
        case .failed: return (event, .mac)
        case .started, .partial, .paused: return nil
        }
    }

    public func talk(_ on: Bool) -> Bool {
        let turn: Int? = line.withLock { line in
            guard on != line.isTalking else { return nil }
            line = Line(isMacClosed: line.isMacClosed, isTalking: on, isEnding: !on, turn: line.turn + 1)
            return line.turn
        }
        guard let turn else { return false }
        if !on { Task { await finish(turn) } }
        return true
    }

    public func hear(_ samples: [Float], rate: Int) {
        guard Self.browserRates.contains(rate) else { return }
        let (ready, left): ([[Float]], Int) = line.withLock { line in
            guard line.isTalking else { return ([], 0) }
            if rate != line.rate { (line.rate, line.resampler) = (rate, rate == Self.rate ? nil : Resampler(from: Double(rate), to: Double(Self.rate))) }
            line.waiting += line.resampler.map { (try? $0.convert(samples)) ?? [] } ?? samples
            let whole = line.waiting.count / Self.size * Self.size
            let ready = stride(from: 0, to: whole, by: Self.size).map { Array(line.waiting[$0..<$0 + Self.size]) }
            line.waiting.removeFirst(whole)
            return (ready, line.waiting.count)
        }
        let now = ContinuousClock.now
        for (index, samples) in ready.enumerated() {
            let after = (ready.count - 1 - index) * Self.size + left
            send.yield(.init(samples: samples, heard: now - .seconds(Double(after) / Double(Self.rate))))
        }
    }

    public func ended() { line.withLock { if !$0.isTalking { $0.isEnding = false } } }

    public func closeMac(_ isClosed: Bool) { line.withLock { $0.isMacClosed = isClosed } }

    private func finish(_ turn: Int) async {
        while line.withLock({ $0.turn == turn && $0.isEnding }) {
            send.yield(.init(samples: Self.silence, heard: .now))
            try? await Task.sleep(for: tick)
        }
    }
}
