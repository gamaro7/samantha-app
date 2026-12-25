struct Touch {
    static let distance = 24.0, bump = Duration.seconds(1), stillness = Duration.milliseconds(1_500), longest = Duration.seconds(5)

    private let start: ContinuousClock.Instant
    private var last: ContinuousClock.Instant, isSettled: Bool, moved = 0.0, isTold = false

    init(at now: ContinuousClock.Instant, afterStillness: Bool) { (start, last, isSettled) = (now, now, !afterStillness) }

    mutating func begins(moving distance: Double? = nil, at now: ContinuousClock.Instant) -> Bool {
        defer { last = now }
        isSettled = isSettled || now - last > Self.stillness || now - start > Self.longest
        guard isSettled, !isTold else { return false }
        if let distance {
            moved = (now - last > Self.bump ? 0 : moved) + distance
            guard moved >= Self.distance else { return false }
        }
        isTold = true
        return true
    }
}
