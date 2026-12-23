import SwiftUI

struct HerLine: View {
    private static let tile = CGSize(width: 68, height: 32)
    private static let corner = 9.0
    private static let edge = (x: 0.075, y: 0.083)

    let form: Band.Form
    let accent: Color
    var level: @Sendable () -> Double = { Band.stillLevel }
    @Environment(\.pillSize) private var size

    var body: some View {
        HerDrawing(form: form, edge: Self.edge, level: level)
            .frame(width: size.space(Self.tile.width), height: size.space(Self.tile.height))
            .background(accent, in: .rect(cornerRadius: size.space(Self.corner)))
    }
}

struct HerDrawing: View {
    let form: Band.Form
    var edge = (x: 0.0, y: 0.0)
    var level: @Sendable () -> Double = { Band.stillLevel }

    var body: some View {
        LineDrawing(ink: .white) { [form, edge, level] seconds, area in
            LineShape(Band.pieces(form, at: seconds, level: level(), in: area.insetBy(dx: area.width * edge.x, dy: area.height * edge.y)))
        }
    }
}

struct HerRibbon: View {
    var pace = 1.0
    let look: Ribbon.Look
    let ink: Color

    var body: some View {
        LineDrawing(ink: ink) { [pace, look] seconds, area in
            LineShape([Band.Piece(spots: Ribbon.spots(at: seconds.map { $0 * pace }, in: area, look: look), isClosed: true)], glow: look.glow)
        }
    }
}

struct HerAtRest: View {
    let size: CGSize

    var body: some View {
        let scale = min(size.width / 480, size.height / 216), look = Ribbon.Look(thin: 3.1 * scale, thick: 10.4 * scale, glow: 160.0 / 185 * scale)
        HerRibbon(pace: 0.5, look: look, ink: .white).frame(width: size.width + 2 * Ribbon.reach(look), height: size.height)
    }
}
