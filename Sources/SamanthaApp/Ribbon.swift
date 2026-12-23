import SwiftUI

package enum Ribbon {
    package struct Look: Sendable {
        package var thin: Double
        package var thick: Double
        package var floor = 0.02
        package var glow = 0.0
        package var tall = 1.0
        package var depth = 0.5

        package init(thin: Double, thick: Double, floor: Double = 0.02, glow: Double = 0, tall: Double = 1, depth: Double = 0.5) {
            (self.thin, self.thick, self.floor, self.glow, self.tall, self.depth) = (thin, thick, floor, glow, tall, depth)
        }
    }

    package struct Shape {
        package let path: Path
        package let level: Double
        package let isGlow: Bool
        package var from = CGPoint.zero
        package var to = CGPoint.zero
        package var start = 0.0
        package var end = 0.0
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
    static let runPoints = 8
    static let roundPoints = 32
    static let sharpest = 0.4
    static let glowReach = [2.4, 1.1]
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

    static func level(_ brightness: Double) -> Double { peak * brightness }

    package static func reach(_ look: Look) -> Double { (look.thin + look.thick) / 2 + glowReach[0] * look.glow }

    package static func spots(at seconds: Double?, in area: CGRect, look: Look, count: Int = 240) -> [Spot] {
        guard area.width > 0, area.height > 0 else { return [] }
        let light = seconds.map { self.light(at: $0, floor: look.floor) } ?? 1
        let half = max(0, area.width / 2 - reach(look))
        return points(at: seconds ?? brightest, count: count).map { point in
            let shine = light + (1 - light) * keep * smoothstep(0.6, 0.95, point.x)
            return Spot(x: area.midX + point.x * half, y: area.midY + point.y * half * look.tall, front: point.front,
                        width: (look.thin + look.thick * pow(point.front, 1.5)) * (0.45 + 0.55 * shine),
                        level: level(shine * (1 - look.depth + look.depth * point.front)))
        }
    }

    package static func shapes(at seconds: Double?, in area: CGRect, look: Look, count: Int = 240) -> [Shape] {
        outlines(spots(at: seconds, in: area, look: look, count: count), isClosed: true, glow: look.glow)
    }

    struct Rib: Sendable {
        let spot: Spot
        let across: CGPoint

        func side(_ reach: Double) -> CGPoint { CGPoint(x: spot.x + across.x * reach, y: spot.y + across.y * reach) }
    }

    struct Run: Sendable {
        let from: Spot
        let to: Spot
        let level: Double
        let depth: Double
        var strips: [[Rib]] = []
        var rounds: [Spot] = []

        var isLit: Bool { level >= 0.3 }

        func outline(_ extra: Double) -> Path {
            Path { path in
                for strip in strips {
                    path.addLines(strip.map { $0.side($0.spot.width / 2 + extra) } + strip.reversed().map { $0.side(-$0.spot.width / 2 - extra) })
                    path.closeSubpath()
                }
                for spot in rounds {
                    let radius = spot.width / 2 + extra
                    path.addLines((0..<roundPoints).map { i in
                        let angle = -2 * .pi * Double(i) / Double(roundPoints)
                        return CGPoint(x: spot.x + radius * cos(angle), y: spot.y + radius * sin(angle))
                    })
                    path.closeSubpath()
                }
            }
        }
    }

    static func runs(_ spots: [Spot], isClosed: Bool) -> [Run] {
        let n = spots.count, steps = isClosed ? n : n - 1
        guard n > 1 else { return [] }
        let ways = (0..<steps).map { i in
            let from = spots[i], to = spots[(i + 1) % n], dx = to.x - from.x, dy = to.y - from.y, length = max(hypot(dx, dy), 1e-9)
            return (x: dx / length, y: dy / length, length: length)
        }
        func across(_ x: Double, _ y: Double) -> CGPoint {
            let length = max(hypot(x, y), 1e-9)
            return CGPoint(x: -y / length, y: x / length)
        }
        let bends = (0..<n).map { i -> CGPoint? in
            guard isClosed || i > 0 && i < n - 1 else { return nil }
            let before = ways[(i + steps - 1) % steps], after = ways[i]
            let bend = abs(atan2(before.x * after.y - before.y * after.x, before.x * after.x + before.y * after.y))
            return bend > sharpest || bend * spots[i].width > min(before.length, after.length) ? nil : across(before.x + after.x, before.y + after.y)
        }
        func isFront(_ i: Int) -> Bool { spots[i % n].front > 0.5 }
        let start = isClosed ? (0..<n).first { isFront($0) != isFront($0 + n - 1) } ?? 0 : 0
        var runs: [Run] = [], k = 0
        while k < n {
            let from = (start + k) % n
            var count = 1
            while k + count < n, count < runPoints, isFront(start + k + count) == isFront(from) { count += 1 }
            k += count
            let last = isClosed ? min(count + 1, n) : min(count + 1, n - 1 - from)
            guard last >= 1 else { continue }
            let members = (0..<count).map { spots[(from + $0) % n] }
            var run = Run(from: spots[from], to: spots[(from + last) % n], level: members.map(\.level).reduce(0, +) / Double(count), depth: members.map(\.front).reduce(0, +) / Double(count))
            var strip: [Rib] = []
            for i in from...from + last {
                let spot = spots[i % n], before = ways[(i + steps - 1) % steps], after = ways[i % steps]
                if let across = bends[i % n] {
                    strip.append(Rib(spot: spot, across: across))
                    continue
                }
                run.rounds.append(spot)
                if !strip.isEmpty { run.strips.append(strip + [Rib(spot: spot, across: across(before.x, before.y))]) }
                strip = i < from + last ? [Rib(spot: spot, across: across(after.x, after.y))] : []
            }
            if strip.count > 1 { run.strips.append(strip) }
            runs.append(run)
        }
        return isClosed ? runs.sorted { $0.depth < $1.depth } : runs
    }

    static func halo(_ runs: [Run]) -> Double {
        let lit = runs.filter(\.isLit)
        return lit.isEmpty ? 0 : lit.map(\.level).reduce(0, +) / Double(lit.count) * halo
    }

    static func outlines(_ spots: [Spot], isClosed: Bool, glow: Double = 0) -> [Shape] {
        let runs = runs(spots, isClosed: isClosed), light = halo(runs)
        let glows = glow > 0 && light > 0 ? glowReach.map { reach in
            Shape(path: Path { path in runs.filter(\.isLit).forEach { path.addPath($0.outline(reach * glow)) } }, level: light, isGlow: true)
        } : []
        return glows + runs.filter { $0.level > 0 }.map { run in
            Shape(path: run.outline(0), level: run.level, isGlow: false, from: CGPoint(x: run.from.x, y: run.from.y), to: CGPoint(x: run.to.x, y: run.to.y), start: run.from.level, end: run.to.level)
        }
    }

    static func parts(_ color: CGColor) -> [CGFloat] {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let parts = color.converted(to: space, intent: .defaultIntent, options: nil)?.components, parts.count == 4 else { return [0, 0, 0, 1] }
        return parts
    }

    package static func paint(_ shapes: [Shape], in cg: CGContext, ink: CGColor, ground: CGColor?) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return }
        let inkParts = parts(ink), groundParts = ground.map(parts)
        func color(_ level: Double, isGlow: Bool = false) -> CGColor? {
            guard let groundParts, !isGlow else { return CGColor(colorSpace: space, components: Array(inkParts[0..<3]) + [inkParts[3] * level]) }
            return CGColor(colorSpace: space, components: (0..<3).map { groundParts[$0] + (inkParts[$0] - groundParts[$0]) * level } + [1])
        }
        let isSeeThrough = ground == nil
        if isSeeThrough { cg.beginTransparencyLayer(auxiliaryInfo: nil) }
        for shape in shapes {
            let outline = shape.path.cgPath
            if shape.isGlow {
                if let glow = color(shape.level, isGlow: true) { cg.setFillColor(glow) }
                cg.addPath(outline)
                cg.fillPath()
                continue
            }
            cg.saveGState()
            if isSeeThrough { cg.setBlendMode(.copy) }
            cg.addPath(outline)
            cg.clip()
            if hypot(shape.to.x - shape.from.x, shape.to.y - shape.from.y) > 1e-6, let from = color(shape.start), let to = color(shape.end),
               let gradient = CGGradient(colorsSpace: space, colors: [from, to] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: shape.from, end: shape.to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            } else if let flat = color(shape.level) {
                cg.setFillColor(flat)
                cg.fill(outline.boundingBoxOfPath)
            }
            cg.restoreGState()
        }
        if isSeeThrough { cg.endTransparencyLayer() }
    }

    package static func paint(_ shapes: [Shape], in context: GraphicsContext, ink: Color, ground: Color? = nil) {
        let environment = context.environment
        context.withCGContext { cg in
            paint(shapes, in: cg, ink: ink.resolve(in: environment).cgColor, ground: ground?.resolve(in: environment).cgColor)
        }
    }

    package static func draw(in context: GraphicsContext, at seconds: Double?, in area: CGRect, look: Look, ink: Color, ground: Color? = nil) {
        paint(shapes(at: seconds, in: area, look: look), in: context, ink: ink, ground: ground)
    }
}
