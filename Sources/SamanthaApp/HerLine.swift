import SwiftUI

/// The one line that is her. Each state has its own shape, so colour is never the only clue.
struct HerLine: View {
    enum Form: CaseIterable { case listening, thinking, acting, speaking, needsYou, paused, muted, problem }

    let form: Form
    /// How loud the user is, from 0 to 1.
    var level: () -> Double = { 0.7 }
    @Environment(\.accessibilityReduceMotion) private var isStill

    private var moves: Bool { !isStill && ![.paused, .muted, .problem].contains(form) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moves)) { context in
            let time = moves ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600) : 0.4
            Self.path(form, at: time, level: moves ? level() : 0.7)
                .stroke(style: .init(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 68, height: 30)
        .accessibilityHidden(true)
    }

    /// Drawn in 68 by 30 points.
    static func path(_ form: Form, at t: Double, level: Double) -> Path {
        Path { path in
            func line(_ points: (Double, Double)...) { path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) }) }
            /// A line across, raised by `height` at each point from 0 to 1.
            func wave(_ height: (Double) -> Double) {
                path.addLines((0...34).map { let u = Double($0) / 34; return CGPoint(x: 4 + 60 * u, y: 15 + height(u)) })
            }
            switch form {
            case .listening:
                let size = 0.2 + level * (0.75 + 0.25 * sin(t * 3.1))
                wave { sin(.pi * $0) * (6 * sin($0 * 26 + t * 9) + 4.5 * sin($0 * 43 - t * 13)) * size }
            case .speaking:
                wave { sin(.pi * $0) * 11 * sin($0 * 9.4 - t * 5) * (0.75 + 0.25 * sin(t * 2.3)) }
            case .needsYou:
                wave { -12 * exp(-pow($0 - 0.5, 2) / 0.012) * (0.8 + 0.2 * sin(t * 2.6)) }
            case .thinking:
                path.addLines((0...40).map {
                    let angle = Double($0) / 40 * .pi * 1.75 + t * 3.4
                    return CGPoint(x: 34 + 20 * cos(angle), y: 15 + 11 * sin(2 * angle) / 1.15)
                })
            case .acting:
                let tip = 8 + 42 * min(1, (t * 0.7).truncatingRemainder(dividingBy: 1) * 1.5)
                line((4, 15), (tip, 15))
                line((tip - 6, 9), (tip, 15), (tip - 6, 21))
                path.addEllipse(in: CGRect(x: 58, y: 11, width: 8, height: 8))
            case .paused:
                line((4, 15), (27, 15))
                line((41, 15), (64, 15))
            case .muted:
                line((4, 15), (64, 15))
                line((24, 25), (44, 5))
            case .problem:
                line((4, 15), (25, 15), (30, 7), (38, 23), (43, 15), (64, 15))
            }
        }
    }
}
