import AppKit
import SwiftUI

package enum Loop {
    package struct Pose: Sendable {
        package var turn: Double
        package var tilt: Double
        package init(turn: Double, tilt: Double = 0.42) { (self.turn, self.tilt) = (turn, tilt) }
    }

    package static let still = Pose(turn: 0.2, tilt: 0.15)

    package static func pose(at seconds: Double, period: Double = 7, tilt: Double = 0.42) -> Pose {
        let phase = seconds / period * 2 * .pi
        let lingersFacingFront = 0.35 * sin(2 * phase)
        return Pose(turn: phase - lingersFacingFront, tilt: tilt + 0.08 * sin(seconds * 0.9))
    }

    private static let depth = 0.62
    private static let eye = 3.4

    private static func point(_ s: Double, _ pose: Pose) -> (x: Double, y: Double, near: Double) {
        let x = cos(s), y = sin(2 * s) / 2, z = sin(s) * depth
        let x1 = x * cos(pose.turn) + z * sin(pose.turn), z1 = z * cos(pose.turn) - x * sin(pose.turn)
        let y2 = y * cos(pose.tilt) - z1 * sin(pose.tilt), z2 = z1 * cos(pose.tilt) + y * sin(pose.tilt)
        let scale = eye / (eye - z2)
        return (x1 * scale, y2 * scale, z2)
    }

    private static func reach(tilt: Double) -> (x: Double, y: Double) {
        var reach = (x: 0.0, y: 0.0)
        for turn in stride(from: 0.0, to: 2 * .pi, by: .pi / 18) {
            for s in stride(from: 0.0, to: 2 * .pi, by: .pi / 36) {
                let p = point(s, Pose(turn: turn, tilt: tilt))
                reach = (max(reach.x, abs(p.x)), max(reach.y, abs(p.y)))
            }
        }
        return reach
    }

    private static func points(_ pose: Pose, in area: CGRect, count: Int, isStill: Bool) -> [(point: CGPoint, near: Double)] {
        let raw = (0..<count).map { point(Double($0) / Double(count) * 2 * .pi, pose) }
        var (middle, reach) = ((x: 0.0, y: 0.0), reach(tilt: pose.tilt))
        if isStill, let left = raw.map(\.x).min(), let right = raw.map(\.x).max(), let top = raw.map(\.y).min(), let bottom = raw.map(\.y).max() {
            (middle, reach) = (((left + right) / 2, (top + bottom) / 2), ((right - left) / 2, (bottom - top) / 2))
        }
        let scale = min(area.width / 2 / reach.x, area.height / 2 / reach.y)
        let points = raw.map { p in
            (CGPoint(x: area.midX + (p.x - middle.x) * scale, y: area.midY + (p.y - middle.y) * scale), p.near)
        }
        let low = points.map(\.1).min() ?? 0, high = points.map(\.1).max() ?? 1
        return points.map { ($0.0, ($0.1 - low) / max(high - low, 0.001)) }
    }

    package static func draw(in context: GraphicsContext, _ pose: Pose, area: CGRect, width: Double, gap: Double = 0, count: Int = 240,
                             isStill: Bool = false, colors: (near: Color, far: Color)? = nil) {
        let points = points(pose, in: area, count: count, isStill: isStill)
        let n = points.count
        func at(_ i: Int) -> (point: CGPoint, near: Double) { points[(i % n + n) % n] }
        func isFront(_ i: Int) -> Bool { at(i).near > 0.5 }
        func outline(_ from: Int, _ to: Int, extra: Double) -> Path {
            var left: [CGPoint] = [], right: [CGPoint] = []
            for i in from...to {
                let (p, near) = at(i), before = at(i - 1).point, after = at(i + 1).point
                var (dx, dy) = (after.x - before.x, after.y - before.y)
                let length = max(hypot(dx, dy), 0.0001)
                (dx, dy) = (dx / length, dy / length)
                let half = width * (0.58 + 0.42 * near) / 2 + extra
                left.append(CGPoint(x: p.x - dy * half, y: p.y + dx * half))
                right.append(CGPoint(x: p.x + dy * half, y: p.y - dx * half))
            }
            return Path { $0.addLines(left + right.reversed()); $0.closeSubpath() }
        }
        let start = (0..<n).first { !isFront($0 - 1) && isFront($0) } ?? 0
        var stretches: [(from: Int, to: Int, isFront: Bool)] = []
        var i = start
        while i < start + n {
            var j = i
            while j + 1 < start + n, isFront(j + 1) == isFront(i) { j += 1 }
            stretches.append((i - 1, j + 1, isFront(i)))
            i = j + 1
        }
        let ink: GraphicsContext.Shading = colors.map { .color($0.near) } ?? .foreground
        context.drawLayer { layer in
            for stretch in stretches where !stretch.isFront {
                guard let colors else {
                    layer.fill(outline(stretch.from, stretch.to, extra: 0), with: ink)
                    continue
                }
                let order = (stretch.from..<stretch.to).sorted { at($0).near < at($1).near }
                for i in order {
                    let (a, b) = (at(i), at(i + 1)), near = (a.near + b.near) / 2
                    let piece = Path { $0.move(to: a.point); $0.addLine(to: b.point) }
                    layer.stroke(piece, with: .color(colors.far.mix(with: colors.near, by: min(1, near / 0.5))),
                                 style: .init(lineWidth: width * (0.58 + 0.42 * near), lineCap: .round))
                }
            }
            if gap > 0 {
                var cut = layer
                cut.blendMode = .destinationOut
                for stretch in stretches where stretch.isFront && stretch.to - stretch.from > 8 {
                    cut.fill(outline(stretch.from + 4, stretch.to - 4, extra: gap), with: .color(.black))
                }
            }
            for stretch in stretches where stretch.isFront { layer.fill(outline(stretch.from, stretch.to, extra: 0), with: ink) }
        }
    }

    package static func line(_ pose: Pose, in area: CGRect, count: Int = 96) -> [CGPoint] {
        points(pose, in: area, count: count, isStill: true).map(\.point)
    }
}

struct TurningLoop: View {
    var isTurning = true
    var width = 3.2
    var gap = 0.0
    var period = 7.0
    var colors: (near: Color, far: Color)?
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    var body: some View {
        let isStill = reducesMotion || !isTurning
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            Canvas { canvas, size in
                let inset = width / 2 + gap
                Loop.draw(in: canvas, isStill ? Loop.still : Loop.pose(at: seconds, period: period),
                          area: CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset), width: width, gap: gap,
                          isStill: isStill, colors: colors)
            }
        }
        .accessibilityHidden(true)
    }
}

package enum Her {
    package static let peach = Color(red: 1.0, green: 0.66, blue: 0.52)
    package static let coral = Color(red: 0.96, green: 0.40, blue: 0.31)
    package static let ember = Color(red: 0.84, green: 0.25, blue: 0.22)
    package static let glow = Color(red: 1.0, green: 0.80, blue: 0.68)
    package static let line = Color(red: 1.0, green: 0.975, blue: 0.955)
    package static let fadedLine = Color(red: 0.99, green: 0.78, blue: 0.70)

    package static func ground(_ context: GraphicsContext, _ shape: Path, _ area: CGRect) {
        context.fill(shape, with: .linearGradient(Gradient(stops: [.init(color: peach, location: 0), .init(color: coral, location: 0.55), .init(color: ember, location: 1)]),
                                                  startPoint: CGPoint(x: area.midX, y: area.minY), endPoint: CGPoint(x: area.midX, y: area.maxY)))
        context.fill(shape, with: .radialGradient(Gradient(colors: [glow.opacity(0.55), glow.opacity(0)]),
                                                  center: CGPoint(x: area.midX, y: area.minY + area.height * 0.45), startRadius: 0, endRadius: area.width * 0.55))
    }
}

package struct AppIconArt: View {
    package let pixels: Double
    package var pose = Loop.still
    package init(pixels: Double, pose: Loop.Pose = Loop.still) { (self.pixels, self.pose) = (pixels, pose) }

    package var body: some View {
        Canvas { context, size in
            let unit = size.width / 1_024
            let tile = CGRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
            let shape = Path(roundedRect: tile, cornerRadius: 185.4 * unit, style: .continuous)
            context.drawLayer { shadow in
                shadow.addFilter(.shadow(color: .black.opacity(0.28), radius: 14 * unit, y: 10 * unit))
                shadow.fill(shape, with: .color(Her.ember))
            }
            Her.ground(context, shape, tile)
            let isSmall = pixels <= 32
            let pose = isSmall ? Loop.Pose(turn: 0.1, tilt: 0.08) : pose
            let boost = min(pixels <= 16 ? 3 : 4, max(1, pow(256 / pixels, 0.6)))
            let width = 34 * unit * boost
            let area = tile.insetBy(dx: (isSmall ? 70 : 118) * unit, dy: (isSmall ? 200 : 220) * unit)
            if pixels >= 128 {
                context.drawLayer { glow in
                    glow.addFilter(.blur(radius: 22 * unit))
                    glow.opacity = 0.5
                    Loop.draw(in: glow, pose, area: area, width: width * 1.6, count: 360, isStill: true)
                }
            }
            Loop.draw(in: context, pose, area: area, width: width, gap: isSmall ? 0 : width * 0.55, count: 360, isStill: true,
                      colors: (Her.line, Her.fadedLine))
        }
        .foregroundStyle(Her.line)
        .frame(width: pixels, height: pixels)
    }

    @MainActor package static func png(pixels: Int, pose: Loop.Pose = Loop.still) -> Data? {
        let renderer = ImageRenderer(content: AppIconArt(pixels: Double(pixels), pose: pose))
        renderer.scale = 1
        guard let image = renderer.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}
