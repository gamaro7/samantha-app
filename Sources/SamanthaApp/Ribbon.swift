import SwiftUI

package enum Ribbon {
    package struct Look: Sendable {
        package var thin: Double
        package var thick: Double
        package var floor = 0.02
        package var glow = 0.0
        package var tall = 1.0

        package init(thin: Double, thick: Double, floor: Double = 0.02, glow: Double = 0, tall: Double = 1) {
            (self.thin, self.thick, self.floor, self.glow, self.tall) = (thin, thick, floor, glow, tall)
        }
    }

    package struct Shape {
        package let path: Path
        package let level: Double
        package let isGlow: Bool
    }

    package struct Point: Sendable {
        package let x: Double
        package let y: Double
        package let front: Double
    }

    package struct Spot: Sendable {
        package let x: Double
        package let y: Double
        package let front: Double
        package let width: Double
        package let level: Double
    }

    package static let turn = 1.2
    package static let fade = 0.6
    package static let twist = 3.93
    static let offset = 0.042
    static let height = 0.18
    static let blunt = 0.75
    static let peak = 0.92
    static let keep = 0.75
    static let halo = 0.07
    static let levels = 10.0
    static let brightest = fade * (0.5 - offset)

    package static func points(at seconds: Double, count: Int) -> [Point] {
        let turning = 2 * .pi * seconds / turn
        return (0..<count).map { i in
            let s = Double(i) / Double(count) * 2 * .pi, x = cos(s), side = sin(s)
            let r = height * (side < 0 ? -1 : 1) * pow(abs(side), blunt), angle = twist * x + turning
            return Point(x: x, y: r * sin(angle), front: (r * cos(angle) / height + 1) / 2)
        }
    }

    package static func light(at seconds: Double, floor: Double) -> Double {
        let phase = (seconds / fade + offset).truncatingRemainder(dividingBy: 1)
        return floor + (1 - floor) * sin(.pi * (phase < 0 ? phase + 1 : phase))
    }

    static func smoothstep(_ low: Double, _ high: Double, _ x: Double) -> Double {
        let u = min(1, max(0, (x - low) / (high - low)))
        return u * u * (3 - 2 * u)
    }

    static func level(_ brightness: Double) -> Double { (peak * brightness * levels).rounded() / levels }

    package static func reach(_ look: Look) -> Double { (look.thin + look.thick) / 2 + 2.4 * look.glow }

    package static func spots(at seconds: Double?, in area: CGRect, look: Look, count: Int = 240) -> [Spot] {
        guard area.width > 0, area.height > 0 else { return [] }
        let light = seconds.map { self.light(at: $0, floor: look.floor) } ?? 1
        let half = max(0, area.width / 2 - reach(look))
        return points(at: seconds ?? brightest, count: count).map { point in
            let shine = light + (1 - light) * keep * smoothstep(0.6, 0.95, point.x)
            return Spot(x: area.midX + point.x * half, y: area.midY + point.y * half * look.tall, front: point.front,
                        width: (look.thin + look.thick * pow(point.front, 1.5)) * (0.45 + 0.55 * shine),
                        level: level(shine * (0.5 + 0.5 * point.front)))
        }
    }

    package static func shapes(at seconds: Double?, in area: CGRect, look: Look, count: Int = 240) -> [Shape] {
        outlines(spots(at: seconds, in: area, look: look, count: count), isClosed: true, glow: look.glow)
    }

    static func outlines(_ spots: [Spot], isClosed: Bool, glow: Double = 0) -> [Shape] {
        let n = spots.count
        guard n > 1 else { return [] }
        func at(_ i: Int) -> Spot { spots[isClosed ? (i % n + n) % n : min(n - 1, max(0, i))] }
        let normals = (0..<n).map { i in
            let before = at(i - 1), after = at(i + 1)
            let dx = after.x - before.x, dy = after.y - before.y, length = max(hypot(dx, dy), 0.0001)
            return (x: -dy / length, y: dx / length)
        }
        func key(_ i: Int) -> Double { at(i).level * 2 + (at(i).front > 0.5 ? 1 : 0) }
        let start = isClosed ? (0..<n).first { key($0) != key($0 + n - 1) } ?? 0 : 0
        var runs: [(from: Int, count: Int, level: Double, depth: Double)] = []
        var k = 0
        while k < n {
            let from = (start + k) % n
            var count = 1
            while k + count < n, key(start + k + count) == key(from) { count += 1 }
            let depth = (0..<count).map { spots[(from + $0) % n].front }.reduce(0, +) / Double(count)
            runs.append((from, count, spots[from].level, depth))
            k += count
        }
        if isClosed { runs.sort { $0.depth < $1.depth } }
        func outline(_ run: (from: Int, count: Int, level: Double, depth: Double), extra: Double) -> Path? {
            let last = isClosed ? run.count : min(run.count, n - 1 - run.from)
            guard last >= 1 else { return nil }
            let side = (0...last).map { (run.from + $0) % n }
            func edge(_ i: Int, _ sign: Double) -> CGPoint {
                let h = (spots[i].width / 2 + extra) * sign
                return CGPoint(x: spots[i].x + normals[i].x * h, y: spots[i].y + normals[i].y * h)
            }
            return Path { path in
                path.addLines(side.map { edge($0, 1) } + side.reversed().map { edge($0, -1) })
                path.closeSubpath()
            }
        }
        let glows = glow > 0 ? runs.filter { $0.level >= 0.3 }.flatMap { run in
            [2.4, 1.1].compactMap { extra in outline(run, extra: extra * glow).map { Shape(path: $0, level: run.level * halo, isGlow: true) } }
        } : []
        return glows + runs.filter { $0.level > 0 }.compactMap { run in outline(run, extra: 0).map { Shape(path: $0, level: run.level, isGlow: false) } }
    }

    package static func paint(_ shapes: [Shape], in context: GraphicsContext, ink: Color? = nil, ground: Color? = nil) {
        for shape in shapes {
            if let ink, let ground, !shape.isGlow {
                context.fill(shape.path, with: .color(ground.mix(with: ink, by: shape.level, in: .device)))
            } else {
                var layer = context
                layer.opacity = shape.level
                layer.fill(shape.path, with: ink.map { .color($0) } ?? .foreground)
            }
        }
    }

    package static func draw(in context: GraphicsContext, at seconds: Double?, in area: CGRect, look: Look, ink: Color? = nil, ground: Color? = nil) {
        paint(shapes(at: seconds, in: area, look: look), in: context, ink: ink, ground: ground)
    }
}

struct RibbonView: View {
    var isTurning = true
    let look: Ribbon.Look
    var ink: Color?
    var ground: Color?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let isStill = reducesMotion || !isTurning
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            Canvas { canvas, size in
                Ribbon.draw(in: canvas, at: isStill ? nil : seconds, in: CGRect(origin: .zero, size: size), look: look, ink: ink, ground: ground)
            }
        }
        .accessibilityHidden(true)
    }
}
