import AppKit
import SamanthaApp
import SwiftUI

struct DiskImageBackground: View {
    static let size = CGSize(width: 640, height: 420)
    static let cream = Color(red: 1, green: 0.973, blue: 0.957)
    static let blush = Color(red: 1, green: 0.918, blue: 0.882)
    static let ink = Color(red: 0.66, green: 0.2, blue: 0.15)
    static let appCentre = CGPoint(x: 170, y: 190)
    static let applicationsCentre = CGPoint(x: 470, y: 190)

    var body: some View {
        ZStack {
            Canvas { context, size in
                let area = CGRect(origin: .zero, size: size)
                context.fill(Path(area), with: .linearGradient(Gradient(colors: [Self.cream, Self.blush]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                context.fill(Path(area), with: .radialGradient(Gradient(colors: [Her.glow.opacity(0.5), Her.glow.opacity(0)]),
                                                               center: CGPoint(x: size.width / 2, y: Self.appCentre.y), startRadius: 0, endRadius: 230))
                context.stroke(arrow, with: .color(Her.coral), style: .init(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
            VStack(spacing: 8) {
                Text("Drag Samantha to Applications").font(.system(size: 17, weight: .semibold))
                Text("The first time you open it, macOS asks you to allow it\nin System Settings, under Privacy & Security.")
                    .font(.system(size: 12)).multilineTextAlignment(.center).opacity(0.85)
            }
            .foregroundStyle(Self.ink)
            .position(x: Self.size.width / 2, y: 342)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }

    private var arrow: Path {
        let start = CGPoint(x: Self.appCentre.x + 92, y: Self.appCentre.y + 6)
        let end = CGPoint(x: Self.applicationsCentre.x - 92, y: Self.applicationsCentre.y + 6)
        let bend = CGPoint(x: (start.x + end.x) / 2, y: start.y - 30)
        let length = hypot(end.x - bend.x, end.y - bend.y)
        let back = CGVector(dx: (bend.x - end.x) / length, dy: (bend.y - end.y) / length)
        func barb(_ angle: Double) -> CGPoint {
            CGPoint(x: end.x + 13 * (back.dx * cos(angle) - back.dy * sin(angle)), y: end.y + 13 * (back.dx * sin(angle) + back.dy * cos(angle)))
        }
        return Path { path in
            path.move(to: start)
            path.addQuadCurve(to: end, control: bend)
            path.move(to: barb(.pi / 6))
            path.addLine(to: end)
            path.addLine(to: barb(-.pi / 6))
        }
    }
}

@MainActor
func drawDiskImageBackground(to folder: URL) throws {
    for scale in [1, 2] {
        let renderer = ImageRenderer(content: DiskImageBackground())
        renderer.scale = Double(scale)
        guard let image = renderer.cgImage, let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw BenchError("The background wasn't drawn")
        }
        try png.write(to: folder.appending(path: "dmg-background\(scale == 2 ? "@2x" : "").png"))
    }
}
