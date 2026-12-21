import SamanthaCore

struct Approach: Sendable {
    enum End: Sendable { case there, stuck, missed }

    private static let near = 0.003, roughly = 0.03, settling = 250.0, patience = 700.0, longWait = 2_500.0, most = 8

    let goal: Double
    private(set) var target = 0.0
    private(set) var length: Double
    private var leg: (share: Double, sent: Double), last: Double, still = 0.0, legs = 1

    var briskly: Double { min(max(abs(target - leg.sent), Double(Glide.Pace.fast.speed)), 200_000) }

    init(to goal: Double, from share: Double, length: Double) {
        (self.goal, self.length, leg, last) = (goal, length, (share, 0), share)
        target = (goal - share) * length
    }

    mutating func look(at share: Double, sent: Double, after milliseconds: Double) -> End? {
        still = share == last ? still + milliseconds : 0
        last = share
        if legs == 1, abs(goal - leg.share) < Self.near { return .there }
        if (share - goal) * (goal - leg.share) > 0, (target - sent) * (goal - leg.share) > 0 { target = sent }
        let hasMoved = share != leg.share, hasArrived = abs(target - sent) < 1
        guard still >= (hasArrived ? hasMoved ? Self.settling : Self.patience : Self.longWait) else { return nil }
        if !hasMoved, legs == 1 { return .stuck }
        if abs(goal - share) < Self.near { return .there }
        guard hasMoved, legs < Self.most else { return abs(goal - share) < Self.roughly ? .there : .missed }
        if abs(share - leg.share) > 0.002 { length = abs((sent - leg.sent) / (share - leg.share)) }
        (leg, still, legs) = ((share, sent), 0, legs + 1)
        target = sent + (goal - share) * length
        return nil
    }
}
