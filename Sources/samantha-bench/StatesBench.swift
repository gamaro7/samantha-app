import Foundation
import SamanthaApp
import SwiftUI

@MainActor
enum StatesBench {
    private enum Way: String, CaseIterable {
        case empty, stroke, strokes, outlines
    }

    private static let forms: [Band.Form] = [.listening, .acting, .speaking, .needsYou, .paused, .muted, .problem]
    private static let budget = 2.0

    static func run(_ options: Options) throws {
        let frames = options.int("frames", 300), runs = options.int("runs", 3), long = options.int("long", 20_000)
        print("Each frame drawn at 2x through ImageRenderer at the pill's 68 x 30, \(frames) frames a run, \(runs) runs. Milliseconds a frame: median of all frames, then each run's 95th percentile.")
        var worst: [Way: Double] = [:]
        for form in forms {
            var times: [Way: [[Double]]] = [:]
            for _ in 1...runs {
                for way in Way.allCases { times[way, default: []].append(frameTimes(way, form, frames: frames)) }
            }
            for way in Way.allCases {
                let all = times[way] ?? [], p95s = all.map { FrameTimes.percentile($0, 0.95) }
                worst[way] = max(worst[way] ?? 0, p95s.max() ?? 0)
                print("\(name(form))  \(way.rawValue.padding(toLength: 9, withPad: " ", startingAt: 0))  median \(format(FrameTimes.percentile(all.flatMap { $0 }, 0.5)))  p95 \(p95s.map(format).joined(separator: " "))")
            }
        }
        report("outlines draw every state within \(format(budget)) ms in every run", (worst[.outlines] ?? .infinity) < budget,
               "worst p95 \(format(worst[.outlines] ?? 0)) ms, against \(format(worst[.stroke] ?? 0)) for one stroke, \(format(worst[.strokes] ?? 0)) for strokes and \(format(worst[.empty] ?? 0)) for an empty canvas")
        FrameTimes.withEveryCoreBusy {
            var busiest = 0.0
            for form in forms {
                let p95s = (1...runs).map { _ in FrameTimes.percentile(frameTimes(.outlines, form, frames: frames), 0.95) }
                busiest = max(busiest, p95s.max() ?? 0)
                print("\(name(form))  under load  outlines  p95 \(p95s.map(format).joined(separator: " "))")
            }
            report("outlines draw every state within \(format(budget * 2)) ms with every core busy", busiest < budget * 2, "worst p95 \(format(busiest)) ms")
        }
        let before = FrameTimes.residentMegabytes()
        let times = (0..<long).map { frame in
            FrameTimes.render(Band.size) { context, area in draw(.outlines, forms[frame % forms.count], context, area, Double(frame) / 30) }
        }
        let growth = FrameTimes.residentMegabytes() - before
        let first = FrameTimes.mean(times.dropFirst(100).prefix(1_000)), last = FrameTimes.mean(times.suffix(1_000))
        report("a frame takes as long after \(long) frames, every state in turn", last < first * 1.25, "\(format(first)) ms in the first thousand, \(format(last)) ms in the last")
        report("memory holds still over \(long) frames", growth < 10, "\(format(growth)) MB more")
        var odd: [String] = []
        for size in [CGSize.zero, CGSize(width: 1, height: 1), CGSize(width: 4_000, height: 1_800)] {
            for seconds in [nil, 0, -12.3, 1e9] as [Double?] {
                for level in [0, 1, -3, 7, .nan] as [Double] {
                    for form in Band.Form.allCases {
                        let shapes = LineShape(Band.pieces(form, at: seconds, level: level, in: CGRect(origin: .zero, size: size))).outlines
                        if shapes.contains(where: { !FrameTimes.isFinite($0.path.boundingRect) || !$0.level.isFinite }) {
                            odd.append("\(name(form)) \(size) at \(seconds.map { "\($0)" } ?? "still"), level \(level)")
                        }
                        _ = FrameTimes.render(CGSize(width: max(size.width, 1), height: max(size.height, 1))) { context, area in
                            LineShape(Band.pieces(form, at: seconds, level: level, in: area)).draw(in: context, ink: Her.coral)
                        }
                    }
                }
            }
        }
        report("odd sizes, times and levels draw without a crash or a point out of reach", odd.isEmpty,
               odd.isEmpty ? "zero, 1 x 1 and 4000 x 1800 points, still, at 0, -12.3 s and 1e9 s, levels 0, 1, -3, 7 and not a number, every state" : odd.joined(separator: ", "))
    }

    private static func name(_ form: Band.Form) -> String { "\(form)".padding(toLength: 9, withPad: " ", startingAt: 0) }
    private static func format(_ value: Double) -> String { FrameTimes.format(value) }

    private static func frameTimes(_ way: Way, _ form: Band.Form, frames: Int) -> [Double] {
        (0..<frames).map { frame in FrameTimes.render(Band.size) { context, area in draw(way, form, context, area, Double(frame) / 30) } }
    }

    private static func draw(_ way: Way, _ form: Band.Form, _ context: GraphicsContext, _ area: CGRect, _ seconds: Double) {
        let level = 0.55 + 0.3 * sin(seconds * 2.1) * sin(seconds * 0.7)
        switch way {
        case .empty: break
        case .stroke:
            for piece in Band.pieces(form, at: seconds, level: level, in: area) {
                let path = Path { path in
                    path.addLines(piece.spots.map { CGPoint(x: $0.x, y: $0.y) })
                    if piece.isClosed { path.closeSubpath() }
                }
                context.stroke(path, with: .color(Her.coral), style: .init(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
            }
        case .strokes:
            for piece in Band.pieces(form, at: seconds, level: level, in: area) {
                let spots = piece.spots, count = piece.isClosed ? spots.count : spots.count - 1
                for i in 0..<count {
                    let a = spots[i], b = spots[(i + 1) % spots.count]
                    context.stroke(Path { $0.move(to: CGPoint(x: a.x, y: a.y)); $0.addLine(to: CGPoint(x: b.x, y: b.y)) },
                                   with: .color(Her.coral.opacity((a.level + b.level) / 2)), style: .init(lineWidth: (a.width + b.width) / 2, lineCap: .round))
                }
            }
        case .outlines: LineShape(Band.pieces(form, at: seconds, level: level, in: area)).draw(in: context, ink: Her.coral)
        }
    }
}
