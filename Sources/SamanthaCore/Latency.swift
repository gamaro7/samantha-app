import Foundation

/// A set of timings in milliseconds.
public struct Timings: Sendable {
    public private(set) var values: [Double] = []

    public init(_ values: [Double] = []) { self.values = values }

    public mutating func add(_ milliseconds: Double) { values.append(milliseconds) }

    /// Nearest-rank percentile: the smallest value that at least `p` percent of values don't exceed.
    public func percentile(_ p: Double) -> Double {
        guard !values.isEmpty else { return .nan }
        let rank = Int((p / 100 * Double(values.count)).rounded(.up))
        return values.sorted()[min(max(rank, 1), values.count) - 1]
    }

    public var typical: Double { percentile(50) }
    /// 95% of values are no slower than this.
    public var slowCase: Double { percentile(95) }
    public var worst: Double { values.max() ?? .nan }

    public var summary: String {
        String(format: "n=%d typical=%.1f ms slow=%.1f ms worst=%.1f ms", values.count, typical, slowCase, worst)
    }
}

extension ContinuousClock.Instant {
    public var millisecondsToNow: Double { (ContinuousClock.now - self).milliseconds }
}

extension Duration {
    public var milliseconds: Double {
        Double(components.seconds) * 1_000 + Double(components.attoseconds) / 1e15
    }
}
