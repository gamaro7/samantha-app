import Testing

@testable import SamanthaControl

@Suite struct StrideTests {
    private static let tick = 1_000.0 / 120

    private func run(_ stride: inout Stride, seconds: Double, every tick: Double = tick) -> [Int] { (0..<Int(seconds * 1_000 / tick)).map { _ in stride.step(after: tick) } }

    @Test(arguments: [20.0, 80, 240, 900, 6_000]) func keepsOnePace(speed: Double) {
        var stride = Stride(speed: speed)
        let steps = run(&stride, seconds: 5)
        #expect(abs(Double(steps.reduce(0, +)) - speed * 5) <= 1 + speed * Self.tick / 1_000)
        #expect(steps.max()! - steps.min()! <= 1, "Every step is the same but for the rounding")
    }

    @Test func goesBackwardsTheSameWay() {
        var down = Stride(speed: 80), up = Stride(speed: 80, isForward: false)
        #expect(run(&down, seconds: 2) == run(&up, seconds: 2).map { -$0 })
    }

    @Test func aStallIsNotMadeUpForWithAJump() {
        var stride = Stride(speed: 240)
        #expect(stride.step(after: 5_000) <= 12)
    }

    @Test(arguments: [3_000.0, -3_000, 40, -1]) func slowsDownAndLandsOnItsGoal(target: Double) {
        var stride = Stride(speed: 2_000, target: 0)
        #expect(run(&stride, seconds: 0.1).allSatisfy { $0 == 0 }, "It waits until the goal is known")
        stride.target = target
        let steps = run(&stride, seconds: 6)
        #expect(stride.sent == target)
        #expect(steps.allSatisfy { $0 == 0 || ($0 < 0) == (target < 0) }, "It never passes the goal")
        #expect(abs(steps.last { $0 != 0 }!) == 1)
    }

    @Test func aGoalThatMovesIsStillMet() {
        var stride = Stride(speed: 900, target: 500)
        _ = run(&stride, seconds: 3)
        stride.target = 420
        _ = run(&stride, seconds: 3)
        #expect(stride.sent == 420)
    }
}
