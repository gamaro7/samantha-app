public struct Readiness: Sendable {
    public enum Hope: Sendable { case sure, maybe }
    public enum Verdict: Equatable, Sendable { case wait, ready, partial, unchanged, empty, loading }

    public struct Sight: Sendable {
        let at: Double, fromBefore: Double, fromLast: Double, flatness: Double, isOnItsWay: Bool
        public fileprivate(set) var hasChanged = false
        public var isBlank: Bool { hasChanged && flatness >= Readiness.blank }

        public init(at: Double, fromBefore: Double, fromLast: Double, flatness: Double, isOnItsWay: Bool = false) {
            (self.at, self.fromBefore, self.fromLast, self.flatness, self.isOnItsWay) = (at, fromBefore, fromLast, flatness, isOnItsWay)
        }
    }

    public static let newText = 5, blank = 0.9
    private static let limit = 10_000.0, patience = 3_000.0

    private let hope: Hope
    private var movedAt = 0.0, filledAt: Double?

    public init(_ hope: Hope) { self.hope = hope }

    public mutating func judge(_ now: Sight, hasNewText: () -> Bool, isLoading: (Sight) -> Bool) -> Verdict {
        var sight = now
        let isAwaited = sight.isOnItsWay && (hope == .sure || sight.at < Self.limit && (sight.at < Self.patience || !hasNewText()))
        sight.hasChanged = !isAwaited && sight.fromBefore >= (hope == .sure ? 0.04 : 0.015)
        if isAwaited || sight.fromLast > 0.02 { movedAt = sight.at }
        let still = sight.at - movedAt, settled = hope == .sure ? 500.0 : 300
        guard sight.hasChanged else {
            if hope == .maybe { return still < 250 || sight.at < Self.patience && isLoading(sight) ? .wait : .ready }
            if !sight.isOnItsWay, still >= settled, hasNewText(), !isLoading(sight) { return .ready }
            if sight.at < Self.limit, still < Self.patience { return .wait }
            guard sight.isOnItsWay || isLoading(sight) else { return .unchanged }
            return sight.at < Self.limit ? .wait : .loading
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
