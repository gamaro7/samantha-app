struct Stride: Sendable {
    var speed: Double
    var target: Double?
    private(set) var sent = 0.0
    private let isForward: Bool
    private var owed = 0.0

    init(speed: Double, isForward: Bool = true, target: Double? = nil) { (self.speed, self.isForward, self.target) = (speed, isForward, target) }

    mutating func step(after milliseconds: Double) -> Int {
        let left = target.map { $0 - sent } ?? (isForward ? .infinity : -.infinity)
        guard abs(left) >= 1 else { owed = 0; return 0 }
        owed += min(speed, max(abs(left) * 6, 40)) * min(milliseconds, 50) / 1_000
        let whole = min(owed, abs(left)).rounded(.down)
        owed -= whole
        sent += left < 0 ? -whole : whole
        return Int(left < 0 ? -whole : whole)
    }
}
