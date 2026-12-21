public struct Glide: Equatable, Sendable {
    public enum Pace: String, CaseIterable, Sendable {
        case slow, steady, fast

        public var speed: Int {
            switch self {
            case .slow: 80
            case .steady: 240
            case .fast: 900
            }
        }
    }

    public static let speeds = 20...6_000

    public var direction: Action.Direction
    public var speed: Int?
    public var goal: Double?

    public init(_ direction: Action.Direction, speed: Int? = nil, goal: Double? = nil) {
        guard goal == 0 || goal == 100 else { (self.direction, self.speed, self.goal) = (direction, speed, goal); return }
        self.direction = direction.isForward == (goal == 100) ? direction : direction.opposite
        self.speed = speed ?? Pace.fast.speed * 5 / 2
    }

    public var pace: Pace {
        switch speed ?? Pace.steady.speed {
        case ...130: .slow
        case 600...: .fast
        default: .steady
        }
    }

    public static func speed(saying pace: String) -> Int { Steering.speed(saying: Words.normalized(pace)) ?? Pace.steady.speed }

    public static func isPaused(by text: String) -> Bool { Steering.pauses(Words.normalized(text)) }
}

extension Action.Direction {
    public var isAcross: Bool { self == .left || self == .right }
    public var isForward: Bool { self == .down || self == .right }

    var opposite: Self {
        switch self {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }
}
