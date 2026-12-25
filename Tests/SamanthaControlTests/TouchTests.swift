import Testing

@testable import SamanthaControl

@Suite struct TouchTests {
    private let start = ContinuousClock.now

    private func touches(_ events: [(at: Double, distance: Double?)], after moment: Touch.Moment = .covering) -> [Double] {
        var touch = Touch(at: start, after: moment)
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

    private func moving(from start: Double, for seconds: Double, by distance: Double) -> [(at: Double, distance: Double?)] {
        stride(from: start, to: start + seconds, by: 0.02).map { ($0, distance) }
    }

    @Test(arguments: [("slowly", 0.1, 3, 1), ("quickly", 0.05, 0.3, 60), ("after a pause", 3, 0.6, 20), ("after a long pause", 40, 2, 8), ("with a stop on the way", 0.1, 1, 10)] as [(String, Double, Double, Double)])
    func theHandThatClickedYesMayLeave(_ how: String, _ begins: Double, _ lasts: Double, _ distance: Double) {
        #expect(touches(moving(from: begins, for: lasts, by: distance), after: .clicking).isEmpty, "\(how)")
        #expect(touches(moving(from: begins, for: lasts, by: distance) + moving(from: begins + lasts + 1.2, for: 0.5, by: 5), after: .clicking).isEmpty, "\(how), and a little further")
    }

    @Test func usingTheMacAfterAYesIsTakingOver() throws {
        #expect(touches([(0.4, nil)], after: .clicking) == [0.4], "A click elsewhere, a drag or a scroll")
        #expect(touches(moving(from: 0.1, for: 0.5, by: 20) + [(0.7, nil)], after: .clicking) == [0.7], "On the way to it too")
        let again = try #require(touches(moving(from: 0.1, for: 0.5, by: 20) + moving(from: 3, for: 1, by: 5), after: .clicking).first)
        #expect(again > 3 && again < 3.2, "The hand came back")
        let goesOn = try #require(touches(moving(from: 2, for: 30, by: 5), after: .clicking).first)
        #expect(goesOn > 7 && goesOn < 7.3, "The hand never rested")
    }

    @Test func workThatNoClickStartedIsStoppedByTheHandAtOnce() throws {
        let grabbed = try #require(touches(moving(from: 2, for: 1, by: 5), after: .working).first)
        #expect(grabbed < 2.2)
        #expect(touches([(0.1, nil)], after: .working) == [0.1])
        #expect(touches(moving(from: 0.01, for: 1.5, by: 5), after: .working).isEmpty, "The hand was still on its way")
        #expect(touches((1...2_000).map { (Double($0) * 1.5, 3) }, after: .working).isEmpty, "A bumped table")
    }

    @Test func faceToFaceWaitsForNoRest() {
        #expect(touches([(0.01, nil)], after: .nothing) == [0.01])
        #expect(touches([(0.01, 10), (0.02, 20)], after: .nothing) == [0.02])
    }
}
