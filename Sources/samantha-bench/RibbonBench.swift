import Foundation
import SamanthaApp
import SwiftUI

@MainActor
enum RibbonBench {
    private enum Way: String, CaseIterable {
        case empty, strokes, outlines
    }

    private struct Place {
        let name: String
        let size: CGSize
        let look: Ribbon.Look
        let ground: Color?
        let budget: Double
    }

    private static let places = [
        Place(name: "pill", size: CGSize(width: 68, height: 30), look: Ribbon.Look(thin: 1.3, thick: 2.6, floor: 0.33), ground: nil, budget: 2),
        Place(name: "setup", size: CGSize(width: 169, height: 72), look: Ribbon.Look(thin: 1.04, thick: 3.46, glow: 160.0 / 185), ground: Her.film, budget: 4),
    ]

    static func run(_ options: Options) throws {
        let frames = options.int("frames", 300), runs = options.int("runs", 3), long = options.int("long", 20_000)
        print("Each frame drawn at 2x through ImageRenderer, \(frames) frames a run, \(runs) runs. Milliseconds a frame, median and 95th percentile.")
        for place in places {
            var worst: [Way: Double] = [:]
            for run in 1...runs {
                for way in Way.allCases {
                    let times = frameTimes(way, place, frames: frames)
                    worst[way] = max(worst[way] ?? 0, FrameTimes.percentile(times, 0.95))
                    print("\(place.name)  run \(run)  \(way.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0))  median \(format(FrameTimes.percentile(times, 0.5)))  p95 \(format(FrameTimes.percentile(times, 0.95)))")
                }
            }
            report("outlines draw a \(place.name) frame within \(format(place.budget)) ms in every run", (worst[.outlines] ?? .infinity) < place.budget,
                   "worst p95 \(format(worst[.outlines] ?? 0)) ms, against \(format(worst[.strokes] ?? 0)) for strokes and \(format(worst[.empty] ?? 0)) for an empty canvas")
        }
        FrameTimes.withEveryCoreBusy {
            for place in places {
                var worst = 0.0
                for run in 1...runs {
                    let times = frameTimes(.outlines, place, frames: frames)
                    worst = max(worst, FrameTimes.percentile(times, 0.95))
                    print("\(place.name)  under load  run \(run)  outlines  median \(format(FrameTimes.percentile(times, 0.5)))  p95 \(format(FrameTimes.percentile(times, 0.95)))")
                }
                report("outlines draw a \(place.name) frame within \(format(place.budget * 2)) ms with every core busy", worst < place.budget * 2, "worst p95 \(format(worst)) ms")
            }
        }
        let before = FrameTimes.residentMegabytes()
        let times = frameTimes(.outlines, places[0], frames: long)
        let growth = FrameTimes.residentMegabytes() - before
        let first = FrameTimes.mean(times.dropFirst(100).prefix(1_000)), last = FrameTimes.mean(times.suffix(1_000))
        report("a pill frame takes as long after \(long) frames", last < first * 1.25, "\(format(first)) ms in the first thousand, \(format(last)) ms in the last")
        report("memory holds still over \(long) frames", growth < 10, "\(format(growth)) MB more")
        var odd: [String] = []
        for size in [CGSize.zero, CGSize(width: 1, height: 1), CGSize(width: 4_000, height: 1_800)] {
            for seconds in [nil, 0, -12.3, 1e9] as [Double?] {
                for place in places {
                    let shapes = Ribbon.shapes(at: seconds, in: CGRect(origin: .zero, size: size), look: place.look)
                    if shapes.contains(where: { !FrameTimes.isFinite($0.path.boundingRect) || !$0.level.isFinite }) { odd.append("\(place.name) \(size) at \(seconds.map { "\($0)" } ?? "still")") }
                    _ = FrameTimes.render(CGSize(width: max(size.width, 1), height: max(size.height, 1))) { context, area in
                        Ribbon.draw(in: context, at: seconds, in: area, look: place.look, ink: Her.cream, ground: place.ground)
                    }
                }
            }
        }
        report("odd sizes and times draw without a crash or a point out of reach", odd.isEmpty, odd.isEmpty ? "zero, 1 x 1 and 4000 x 1800 points, still, at 0, -12.3 s and 1e9 s" : odd.joined(separator: ", "))
    }

    private static func format(_ value: Double) -> String { FrameTimes.format(value) }

    private static func frameTimes(_ way: Way, _ place: Place, frames: Int) -> [Double] {
        (0..<frames).map { frame in
            let seconds = Double(frame) / 30
            return FrameTimes.render(place.size) { context, area in draw(way, place, context, area, seconds) }
        }
    }

    private static func draw(_ way: Way, _ place: Place, _ context: GraphicsContext, _ area: CGRect, _ seconds: Double) {
        if let ground = place.ground { context.fill(Path(area), with: .color(ground)) }
        switch way {
        case .empty: break
        case .strokes: strokes(context, area, seconds, place.look)
        case .outlines: Ribbon.draw(in: context, at: seconds, in: area, look: place.look, ink: Her.cream, ground: place.ground)
        }
    }

    private static func strokes(_ context: GraphicsContext, _ area: CGRect, _ seconds: Double, _ look: Ribbon.Look) {
        let points = Ribbon.points(at: seconds, count: 360), light = Ribbon.light(at: seconds, floor: 0.02)
        let half = area.width / 2 - Ribbon.reach(look)
        func at(_ point: Ribbon.Point) -> CGPoint { CGPoint(x: area.midX + point.x * half, y: area.midY + point.y * half) }
        let order = points.indices.sorted { points[$0].front < points[$1].front }
        func pass(_ layer: GraphicsContext, halo: Bool) {
            for i in order {
                let a = points[i], b = points[(i + 1) % points.count], front = (a.front + b.front) / 2
                let width = (look.thin + look.thick * pow(front, 1.5)) * (0.45 + 0.55 * light)
                layer.stroke(Path { $0.move(to: at(a)); $0.addLine(to: at(b)) },
                             with: .color(Her.cream.opacity(0.92 * light * (0.5 + 0.5 * front) * (halo ? 0.07 : 1))),
                             style: .init(lineWidth: halo ? width + 4.8 * look.glow : width, lineCap: .round))
            }
        }
        if look.glow > 0 {
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: 1.5))
                pass(layer, halo: true)
            }
        }
        pass(context, halo: false)
    }
}
