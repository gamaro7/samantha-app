import Testing

@testable import SamanthaControl

struct ApproachTests {
    struct Place: CustomTestStringConvertible {
        let name: String
        var length = 10_000.0, guess = 1.0, late = 0, every = 1, grain = 0.0, isFixed = false
        var testDescription: String { name }
    }

    static let places: [Place] = [
        Place(name: "exact"), Place(name: "short", length: 300), Place(name: "very long", length: 400_000),
        Place(name: "told 300 ms late", late: 300), Place(name: "told 600 ms late", late: 600), Place(name: "told every 200 ms", every: 200),
        Place(name: "late and now and then", late: 250, every: 150), Place(name: "guessed four times too short", guess: 0.25), Place(name: "guessed far too short", guess: 0.04),
        Place(name: "guessed three times too long", guess: 3), Place(name: "guessed too long and told late", guess: 3, late: 300), Place(name: "whole lines", grain: 14),
        Place(name: "few whole lines", length: 1_400, grain: 14),
    ]

    private func go(to goal: Double, from start: Double, in place: Place) -> (end: Approach.End?, share: Double, seconds: Double, turns: Int) {
        var at = start * place.length, shown = [Double](), told = start, turns = 0, lastStep = 0.0
        var approach = Approach(to: goal, from: start, length: place.length * place.guess), stride = Stride(speed: approach.briskly, target: approach.target)
        for time in Swift.stride(from: 0, to: 20_000, by: 8) {
            let step = Double(stride.step(after: 8))
            if step * lastStep < 0 { turns += 1 }
            if step != 0 { lastStep = step }
            if !place.isFixed { at = min(max(at + step, 0), place.length) }
            shown.append((place.grain == 0 ? at : (at / place.grain).rounded(.down) * place.grain) / place.length)
            if time % 16 == 0 {
                if time % place.every < 16 { told = shown[max(shown.count - 1 - place.late / 8, 0)] }
                let end = approach.look(at: told, sent: stride.sent, after: 16)
                (stride.target, stride.speed) = (approach.target, approach.briskly)
                if let end { return (end, shown.last ?? 0, Double(time) / 1_000, turns) }
            }
        }
        return (nil, shown.last ?? 0, 20, turns)
    }

    @Test(arguments: places) func getsThereAndStops(place: Place) {
        for (start, goal) in [(0.0, 0.5), (0.5, 0.1), (0.1, 0.8), (1, 0.02), (0.3, 1), (0.6, 0)] {
            let went = go(to: goal, from: start, in: place)
            #expect(went.end == .there, "\(start) to \(goal): \(went)")
            #expect(abs(went.share - goal) < 0.012, "\(start) to \(goal): \(went)")
            #expect(went.seconds < 8, "\(start) to \(goal): \(went)")
        }
    }

    @Test func goesStraightThereWhenTheLengthIsRight() {
        for place in Self.places where place.guess == 1 && place.grain == 0 {
            let went = go(to: 0.5, from: 0, in: place)
            #expect(went.turns == 0 && went.seconds < 3, "\(place.name): \(went)")
        }
    }

    @Test func saysWhenNothingMoves() {
        let went = go(to: 0.5, from: 0, in: Place(name: "fixed", isFixed: true))
        #expect(went.end == .stuck && went.seconds < 3.5, "\(went)")
    }

    @Test func isDoneAtOnceWhenItIsThere() {
        let went = go(to: 0.5, from: 0.5, in: Place(name: "exact"))
        #expect(went.end == .there && went.seconds < 0.1 && went.share == 0.5)
    }
}
