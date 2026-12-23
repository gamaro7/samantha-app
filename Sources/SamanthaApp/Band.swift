import SwiftUI

package enum Band {
    package enum Form: CaseIterable, Sendable {
        case listening, thinking, acting, speaking, needsYou, paused, muted, problem
    }

    struct Strand: Sendable {
        var twist: Double
        var turn: Double
        var points: Int
        var thin: Double
        var thick: Double
        var ends = 0.35
        var bright = 1.0
        var depth = 0.5
    }

    struct Solid: Sendable {
        let points: Int
        let width: Double
        let ends: Double
    }

    package struct Piece: Sendable {
        package let spots: [Ribbon.Spot]
        package let isClosed: Bool

        package init(spots: [Ribbon.Spot], isClosed: Bool) { (self.spots, self.isClosed) = (spots, isClosed) }
    }

    package static let size = CGSize(width: 68, height: 30)
    static let middle = 15.0
    static let still = 0.4
    static let stillActing = 0.3
    package static let stillLevel = 0.7
    static let ribbon = Ribbon.Look(thin: 1.3, thick: 2.6, floor: 0.33)
    static let ribbonInset = 2.0
    static let finest = 6
    static let centreShift: [Form: Double] = [.listening: -0.04, .speaking: -0.03, .needsYou: 6.12]

    static let listening = Strand(twist: 4, turn: 1.4, points: 70, thin: 1.3, thick: 2.4)
    static let speaking = Strand(twist: 3.2, turn: -2.4, points: 56, thin: 1.4, thick: 2.6)
    static let needsYou = Strand(twist: 4, turn: 2.6, points: 64, thin: 1.3, thick: 2.6)
    static let acting = Strand(twist: 1.5, turn: -1.4, points: 40, thin: 1.9, thick: 1.5, ends: 0.45)
    static let actingTwistPerPoint = 0.05
    static let paused = Strand(twist: 1.4, turn: 0, points: 24, thin: 1.3, thick: 2.4, ends: 0.3)
    static let pausedBreathSeconds = 4.0
    static let pausedDimmest = 0.7
    static let pausedDriftPoints = 1.0
    static let mutedSheenSeconds = 6.0
    static let mutedBrightness = 0.65
    static let muted = Strand(twist: 2.6, turn: mutedSheenSeconds, points: 48, thin: 1.1, thick: 2, ends: 0.3, bright: mutedBrightness)
    static let problem = Strand(twist: 3, turn: 0, points: 72, thin: 1.3, thick: 2.4, ends: 0.3)
    static let problemPulseSeconds = 3.0
    static let problemRestBrightness = 0.75
    static let problemSwell = 0.2
    static let problemBreakWidth = 0.17
    static let arrowHead = Solid(points: 16, width: 3.1, ends: 0.55)
    static let strike = Solid(points: 12, width: 3.2, ends: 0.55)
    static let ring = (points: 28, width: 2.2, grows: 0.9, dim: 0.6, radius: 4.0)

    package static func pieces(_ form: Form, at seconds: Double?, level: Double = stillLevel, in area: CGRect) -> [Piece] {
        guard area.width > 0, area.height > 0 else { return [] }
        let scale = min(area.width / size.width, area.height / size.height)
        let shift = centreShift[form] ?? 0
        func place(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: area.midX + (x - size.width / 2) * scale, y: area.midY + (y + shift - size.height / 2) * scale)
        }
        if form == .thinking {
            let corner = place(ribbonInset, 0), far = place(size.width - ribbonInset, size.height)
            let look = Ribbon.Look(thin: ribbon.thin * scale, thick: ribbon.thick * scale, floor: ribbon.floor)
            return [Piece(spots: Ribbon.spots(at: seconds, in: CGRect(x: corner.x, y: corner.y, width: far.x - corner.x, height: far.y - corner.y), look: look), isClosed: true)]
        }
        return unitPieces(form, at: seconds, level: level, finer: min(finest, max(1, Int(scale.rounded(.up))))).map { spots, isClosed in
            Piece(spots: spots.map { spot in
                let point = place(spot.x, spot.y)
                return Ribbon.Spot(x: point.x, y: point.y, front: spot.front, width: spot.width * scale, level: spot.level)
            }, isClosed: isClosed)
        }
    }

    typealias Curve = (Double) -> CGPoint

    private static func unitPieces(_ form: Form, at seconds: Double?, level: Double, finer: Int) -> [([Ribbon.Spot], Bool)] {
        let t = seconds ?? still, voice = seconds == nil ? stillLevel : min(1, max(0, level.isFinite ? level : stillLevel))
        func wave(_ height: @escaping (Double) -> Double) -> Curve { { u in CGPoint(x: 4 + 60 * u, y: middle + height(u)) } }
        func band(_ curve: Curve, _ strand: Strand, at t: Double, bright: ((Double) -> Double)? = nil, swell: (Double) -> Double = { _ in 1 }) -> [Ribbon.Spot] {
            var strand = strand
            strand.points *= finer
            return Self.band(curve, strand, at: t, bright: bright, swell: swell)
        }
        func solid(_ curve: Curve, _ solid: Solid, isClosed: Bool = false, bright: Double = 1) -> [Ribbon.Spot] {
            Self.solid(curve, Solid(points: solid.points * finer, width: solid.width, ends: solid.ends), isClosed: isClosed, bright: bright)
        }
        switch form {
        case .thinking:
            return []
        case .listening:
            var strand = listening
            strand.bright = 0.75 + 0.25 * voice
            return [(band(wave { sin(.pi * $0) * (4 * sin($0 * 26 + t * 4.5) + 2.6 * sin($0 * 36 - t * 6)) * (0.25 + 0.7 * voice) }, strand, at: t), false)]
        case .speaking:
            return [(band(wave { sin(.pi * $0) * 11 * sin($0 * 9.4 - t * 5) * (0.75 + 0.25 * sin(t * 2.3)) }, speaking, at: t), false)]
        case .needsYou:
            return [(band(wave { -12 * exp(-pow($0 - 0.5, 2) / 0.012) * (0.8 + 0.2 * sin(t * 2.6)) }, needsYou, at: t), false)]
        case .acting:
            let t = seconds ?? stillActing
            let cycle = (t * 0.7).truncatingRemainder(dividingBy: 1)
            let tip = seconds == nil ? 50.0 : 8 + 42 * min(1, (cycle < 0 ? cycle + 1 : cycle) * 1.5)
            let hit = seconds == nil ? 1 : Ribbon.smoothstep(46, 50, tip)
            var strand = acting
            strand.twist += actingTwistPerPoint * tip
            strand.points = Int((Double(strand.points) * (tip - 4) / 46).rounded(.up))
            return [
                (band(line(CGPoint(x: 4, y: middle), CGPoint(x: tip, y: middle)), strand, at: t), false),
                (solid(polyline([CGPoint(x: tip - 6, y: 9), CGPoint(x: tip, y: middle), CGPoint(x: tip - 6, y: 21)]), arrowHead), false),
                (solid({ u in CGPoint(x: 62 + ring.radius * cos(2 * .pi * u), y: middle + ring.radius * sin(2 * .pi * u)) },
                       Solid(points: ring.points, width: ring.width + ring.grows * hit, ends: 1), isClosed: true, bright: ring.dim + (1 - ring.dim) * hit), true),
            ]
        case .paused:
            let breath = seconds.map { cycle($0, pausedBreathSeconds) } ?? 1, away = pausedDriftPoints * (1 - breath)
            var strand = paused
            strand.bright = pausedDimmest + (1 - pausedDimmest) * breath
            return [(band(line(CGPoint(x: 4 - away, y: middle), CGPoint(x: 27 - away, y: middle)), strand, at: 0), false),
                    (band(line(CGPoint(x: 41 + away, y: middle), CGPoint(x: 64 + away, y: middle)), strand, at: 0), false)]
        case .muted:
            return [(band(line(CGPoint(x: 4, y: middle), CGPoint(x: 64, y: middle)), muted, at: seconds ?? 0), false),
                    (solid(line(CGPoint(x: 24, y: 25), CGPoint(x: 44, y: 5)), strike), false)]
        case .problem:
            let pulse = seconds.map { cycle($0, problemPulseSeconds) } ?? 1
            let corners = [(4.0, middle), (25, middle), (30, 7), (38, 23), (43, middle), (64, middle)].map { CGPoint(x: $0.0, y: $0.1) }
            func atBreak(_ u: Double) -> Double { pulse * exp(-pow((u - 0.5) / problemBreakWidth, 2)) }
            return [(band(polyline(corners), problem, at: 0, bright: { problemRestBrightness + (1 - problemRestBrightness) * atBreak($0) },
                          swell: { 1 + problemSwell * atBreak($0) }), false)]
        }
    }

    private static func taper(_ u: Double, ends: Double) -> Double {
        let arch = sin(.pi * u)
        return ends + (1 - ends) * arch * (2 - arch)
    }

    static func cycle(_ t: Double, _ seconds: Double) -> Double { (1 - cos(2 * .pi * t / seconds)) / 2 }

    static func band(_ curve: Curve, _ strand: Strand, at t: Double, bright: ((Double) -> Double)? = nil, swell: (Double) -> Double = { _ in 1 }) -> [Ribbon.Spot] {
        let spin = strand.turn == 0 ? 0 : 2 * .pi * t / strand.turn
        return (0...strand.points).map { i in
            let u = Double(i) / Double(strand.points), point = curve(u)
            let face = abs(cos(strand.twist * (2 * u - 1) + spin)), taper = taper(u, ends: strand.ends)
            return Ribbon.Spot(x: point.x, y: point.y, front: face, width: (strand.thin + strand.thick * pow(face, 1.5)) * taper * swell(u),
                               level: Ribbon.level((bright?(u) ?? strand.bright) * (1 - strand.depth + strand.depth * face)))
        }
    }

    static func solid(_ curve: Curve, _ solid: Solid, isClosed: Bool = false, bright: Double = 1) -> [Ribbon.Spot] {
        (0...(isClosed ? solid.points - 1 : solid.points)).map { i in
            let u = Double(i) / Double(solid.points), point = curve(u)
            let taper = isClosed ? 1 : taper(u, ends: solid.ends)
            return Ribbon.Spot(x: point.x, y: point.y, front: 1, width: solid.width * taper, level: Ribbon.level(bright))
        }
    }

    static func line(_ from: CGPoint, _ to: CGPoint) -> Curve {
        { u in CGPoint(x: from.x + (to.x - from.x) * u, y: from.y + (to.y - from.y) * u) }
    }

    static func polyline(_ corners: [CGPoint]) -> Curve {
        let lengths = zip(corners, corners.dropFirst()).map { hypot($1.x - $0.x, $1.y - $0.y) }, total = lengths.reduce(0, +)
        return { u in
            var left = u * total
            for (i, length) in lengths.enumerated() {
                if left <= length || i == lengths.count - 1 {
                    let k = length > 0 ? min(1, left / length) : 0
                    return CGPoint(x: corners[i].x + (corners[i + 1].x - corners[i].x) * k, y: corners[i].y + (corners[i + 1].y - corners[i].y) * k)
                }
                left -= length
            }
            return corners[corners.count - 1]
        }
    }
}
