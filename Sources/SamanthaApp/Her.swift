import SwiftUI

package enum Her {
    static let peach = Color(red: 1.0, green: 0.66, blue: 0.52)
    package static let coral = Color(red: 0.96, green: 0.40, blue: 0.31)
    package static let ember = Color(red: 0.84, green: 0.25, blue: 0.22)
    package static let glow = Color(red: 1.0, green: 0.80, blue: 0.68)
    package static let line = Color(red: 1.0, green: 0.975, blue: 0.955)
    package static let film = Color(red: 0.812, green: 0.251, blue: 0.165)
    package static let cream = Color(red: 0.918, green: 0.898, blue: 0.776)

    static func ground(_ context: GraphicsContext, _ shape: Path, _ area: CGRect) {
        context.fill(shape, with: .linearGradient(Gradient(stops: [.init(color: peach, location: 0), .init(color: coral, location: 0.55), .init(color: ember, location: 1)]),
                                                  startPoint: CGPoint(x: area.midX, y: area.minY), endPoint: CGPoint(x: area.midX, y: area.maxY)))
        context.fill(shape, with: .radialGradient(Gradient(colors: [glow.opacity(0.55), glow.opacity(0)]),
                                                  center: CGPoint(x: area.midX, y: area.minY + area.height * 0.45), startRadius: 0, endRadius: area.width * 0.55))
    }
}

package struct AppIconArt: View {
    let pixels: Double
    package init(pixels: Double) { self.pixels = pixels }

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
            let side = tile.width / 128, boost = min(3, max(1, pow(128 / pixels, 0.5)))
            let look = Ribbon.Look(thin: 3 * side * boost, thick: 6.5 * side * boost, tall: 1.9)
            let area = tile.insetBy(dx: tile.width / 10 - Ribbon.reach(look), dy: 0)
            if pixels >= 128 {
                context.drawLayer { glow in
                    glow.addFilter(.blur(radius: 22 * unit))
                    glow.opacity = 0.55
                    Ribbon.draw(in: glow, at: nil, in: area, look: look, ink: Her.line, ground: Her.line)
                }
            }
            Ribbon.draw(in: context, at: nil, in: area, look: look, ink: Her.line, ground: Her.coral)
        }
        .frame(width: pixels, height: pixels)
    }
}
