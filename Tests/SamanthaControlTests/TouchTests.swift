import Testing

@testable import SamanthaControl

@Suite struct TouchTests {
    private let start = ContinuousClock.now

    private func touches(_ events: [(at: Double, distance: Double?)], afterStillness: Bool = true) -> [Double] {
        var touch = Touch(at: start, afterStillness: afterStillness)
        return events.compactMap { event in touch.begins(moving: event.distance, at: start + .seconds(event.at)) ? event.at : nil }
    }

    @Test func theHandThatRaisedTheCoverMayLeaveTheMouse() {
        #expect(touches(stride(from: 0.05, to: 3, by: 0.05).map { ($0, 40) }).isEmpty)
        #expect(touches([(0.1, nil), (0.3, 200), (4, nil)]) == [4], "Then the next touch counts")
    }

    @Test func aHandThatNeverRestsIsATouchAfterFiveSeconds() {
        let first = touches(stride(from: 0.1, to: 30, by: 0.1).map { ($0, 5) }).first ?? 0
        #expect(first > 5 && first < 6)
    }

    @Test func aKeyOrAClickAfterTheRestIsATouchAtOnceAndIsToldOnce() {
        #expect(touches([(2, nil), (2.1, nil), (3, 500)]) == [2])
    }

    @Test func aTableBumpedForDaysIsNoTouch() {
        #expect(touches((1...200_000).map { (Double($0) * 1.5, 3) }).isEmpty)
    }

    @Test func aHandOnTheMouseIsATouchWithinAMoment() {
        #expect(touches((0..<100).map { (60 + Double($0) * 0.02, 2) }) == [60 + 11 * 0.02])
    }

    @Test func faceToFaceWaitsForNoRest() {
        #expect(touches([(0.01, nil)], afterStillness: false) == [0.01])
        #expect(touches([(0.01, 10), (0.02, 20)], afterStillness: false) == [0.02])
    }
}
