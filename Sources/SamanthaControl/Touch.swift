struct Touch {
    enum Moment { case nothing, covering, working, clicking }

    static let distance = 24.0, bump = Duration.seconds(1), stillness = Duration.milliseconds(1_500), longest = Duration.seconds(5)

    private let countsClicks: Bool
    private var start: ContinuousClock.Instant?, last: ContinuousClock.Instant?, isSettled: Bool, moved = 0.0, isTold = false

    init(at now: ContinuousClock.Instant, after moment: Moment) {
        (countsClicks, isSettled) = (moment != .covering, moment == .nothing)
        if moment != .clicking { (start, last) = (now, now) }
    }

    mutating func begins(moving distance: Double? = nil, at now: ContinuousClock.Instant) -> Bool {
        let began = start ?? now, before = last ?? now
        (start, last) = (began, now)
        isSettled = isSettled || now - before > Self.stillness || now - began > Self.longest
        guard isSettled || countsClicks && distance == nil, !isTold else { return false }
        if let distance {
            moved = (now - before > Self.bump ? 0 : moved) + distance
            guard moved >= Self.distance else { return false }
        }
        isTold = true
        return true
    }
}
