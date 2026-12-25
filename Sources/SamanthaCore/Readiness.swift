public struct Readiness: Sendable {
    public enum Hope: Sendable { case sure, maybe }
    public enum Coming: Sendable { case page, loading, answer }
    public enum Verdict: Equatable, Sendable { case wait, ready, partial, unchanged, empty, loading }

    public struct Sight: Sendable {
        let at: Double, fromBefore: Double, fromLast: Double, flatness: Double, coming: Coming?
        public fileprivate(set) var hasChanged = false
        public var isBlank: Bool { hasChanged && flatness >= Readiness.blank }

        public init(at: Double, fromBefore: Double, fromLast: Double, flatness: Double, coming: Coming? = nil) {
            (self.at, self.fromBefore, self.fromLast, self.flatness, self.coming) = (at, fromBefore, fromLast, flatness, coming)
        }
    }

    public static let newText = 5, blank = 0.9
    private static let limit = 10_000.0, patience = 3_000.0, slight = 0.015

    private let hope: Hope
    private var movedAt = 0.0, filledAt: Double?

    public init(_ hope: Hope) { self.hope = hope }

    public mutating func judge(_ now: Sight, hasNewText: () -> Bool, isLoading: (Sight) -> Bool) -> Verdict {
        var sight = now
        let isAwaited = switch sight.coming {
        case .page: hope == .sure || sight.at < Self.limit && (sight.at < Self.patience || !hasNewText())
        case .loading: sight.at < Self.limit && !hasNewText()
        case .answer: sight.at < Self.patience && sight.fromBefore < Self.slight && !hasNewText()
        case nil: false
        }
        sight.hasChanged = !isAwaited && sight.fromBefore >= (hope == .sure ? 0.04 : Self.slight)
        if isAwaited || sight.fromLast > 0.02 { movedAt = sight.at }
        let still = sight.at - movedAt, settled = hope == .sure ? 500.0 : 300
        guard sight.hasChanged else {
            if hope == .maybe {
                if still < 250 || sight.at < Self.patience && isLoading(sight) { return .wait }
                return switch sight.coming {
                case .loading where !hasNewText(): .loading
                case .answer where !hasNewText(): .unchanged
                default: .ready
                }
            }
            if sight.coming != .page, still >= settled, hasNewText(), !isLoading(sight) { return .ready }
            if sight.at < Self.limit, still < Self.patience { return .wait }
            guard [.page, .loading].contains(sight.coming) || isLoading(sight) else { return .unchanged }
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
