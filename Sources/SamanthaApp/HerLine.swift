import SwiftUI

struct HerLine: View {
    private static let tile = CGSize(width: 68, height: 32)
    private static let corner = 9.0
    private static let edge = (x: 0.075, y: 0.083)

    let form: Band.Form
    let accent: Color
    var moves = true
    var level: () -> Double = { Band.stillLevel }
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @Environment(\.pillSize) private var size

    var body: some View {
        let isStill = reducesMotion || !moves
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { context in
            let seconds: Double? = isStill ? nil : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            let voice = isStill ? Band.stillLevel : level()
            Canvas { canvas, area in
                let room = CGRect(origin: .zero, size: area).insetBy(dx: area.width * Self.edge.x, dy: area.height * Self.edge.y)
                Band.draw(in: canvas, form, at: seconds, level: voice, in: room, ink: .white)
            }
        }
        .frame(width: size.space(Self.tile.width), height: size.space(Self.tile.height))
        .background(accent, in: .rect(cornerRadius: size.space(Self.corner)))
        .accessibilityHidden(true)
    }
}
