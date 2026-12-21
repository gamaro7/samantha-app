public struct Readiness: Sendable {
    public enum Hope: Sendable { case sure, maybe }
    public enum Verdict: Equatable, Sendable { case wait, ready, partial, unchanged, empty, loading }

    public struct Sight: Sendable {
        let at: Double, fromBefore: Double, fromLast: Double, flatness: Double
        public fileprivate(set) var hasChanged = false
        public var isBlank: Bool { hasChanged && flatness >= 0.9 }

        public init(at: Double, fromBefore: Double, fromLast: Double, flatness: Double) {
            (self.at, self.fromBefore, self.fromLast, self.flatness) = (at, fromBefore, fromLast, flatness)
        }
    }

    public static let newText = 5
    private static let limit = 10_000.0, patience = 3_000.0

    private let hope: Hope
    private var movedAt = 0.0, filledAt: Double?

    public init(_ hope: Hope) { self.hope = hope }

    public mutating func judge(_ now: Sight, hasNewText: () -> Bool, isLoading: (Sight) -> Bool) -> Verdict {
        var sight = now
        sight.hasChanged = sight.fromBefore >= (hope == .sure ? 0.04 : 0.015)
        if sight.fromLast > 0.02 { movedAt = sight.at }
        let still = sight.at - movedAt, settled = hope == .sure ? 500.0 : 300
        guard sight.hasChanged else {
            if hope == .maybe { return still < 250 || sight.at < Self.patience && isLoading(sight) ? .wait : .ready }
            if still >= settled, hasNewText(), !isLoading(sight) { return .ready }
            return still < Self.patience || sight.at < Self.limit && isLoading(sight) ? .wait : .unchanged
        }
        if sight.isBlank {
            filledAt = nil
            if sight.at >= Self.limit { return .loading }
            return still < Self.patience || isLoading(sight) ? .wait : .empty
        }
        let filled = filledAt ?? sight.at
        filledAt = filled
        let isEnough = sight.at >= Self.limit || still >= 1_000 || sight.at - filled >= Self.patience
        guard isEnough || still >= settled else { return .wait }
        return !isLoading(sight) ? .ready : isEnough ? .partial : .wait
    }
}
