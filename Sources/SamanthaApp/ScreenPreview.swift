import SamanthaCore
import SwiftUI

struct ScreenPreview: View {
    let profile: Profile
    let layout: Preferences.Values

    private static let height = 170.0
    private static let scale = 0.56
    private static let menuBar = 28.0
    private static let secondsEach = 2.8
    private static let loupe = CGSize(width: 104, height: 92)
    private static let iconFromRight = 138.0
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.isOnScreen) private var isOnScreen

    var body: some View {
        TimelineView(.animation(minimumInterval: Self.secondsEach, paused: isStill || !isOnScreen)) { context in
            let turn = Int(context.date.timeIntervalSinceReferenceDate / Self.secondsEach), shown = Self.shown(for: profile)
            screen(isStill ? shown[shown.count - 1] : shown[turn % shown.count])
        }
        .frame(height: Self.height)
        .clipShape(.rect(cornerRadius: 7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(layout.isMenuBarOnly ? "Preview: the menu bar icon, enlarged. No pill shows." : "Preview: the \(layout.pillSize.name.lowercased()) pill at the \(layout.pillPlace.name.lowercased()) of a screen.")
    }

    static func shown(for profile: Profile) -> [Pill] {
        [Pill(hearing: LiveText(settled: ["Search", "for", "trains", "to", "Florence"], changing: ["on", "fri"])), Pill(.thinking, "Thinking"), Pill(.acting, "Pressing Search"), Pill(.speaking, "I’ll be here")]
    }

    private func screen(_ pill: Pill) -> some View {
        let look = layout.isMenuBarOnly ? MenuBarIcon.Look(pill.form, isFilled: true) : MenuBarIcon.Look(nil, isFilled: true)
        return GeometryReader { area in
            let whole = CGSize(width: area.size.width / Self.scale, height: area.size.height / Self.scale)
            ZStack(alignment: .topTrailing) {
                Landscape()
                desktop(whole, look, pill)
                    .frame(width: whole.width, height: whole.height)
                    .scaleEffect(Self.scale, anchor: .topLeading)
                    .frame(width: area.size.width, height: area.size.height, alignment: .topLeading)
                if layout.isMenuBarOnly {
                    enlarged(look, pill.form.name).padding(.top, Self.menuBar * Self.scale + 9).padding(.trailing, Self.iconFromRight * Self.scale - Self.loupe.width / 2)
                }
            }
        }
    }

    private func desktop(_ size: CGSize, _ look: MenuBarIcon.Look, _ pill: Pill) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Text("Safari").bold()
                Text("File")
                Text("Edit")
                Text("View")
                Spacer()
            }
            .font(.system(size: 13))
            .padding(.horizontal, 14)
            .frame(height: Self.menuBar)
            .background(.background.opacity(0.75))
            .overlay(alignment: .trailing) {
                HStack(spacing: 12) {
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                    Text("14:20").monospacedDigit()
                }
                .font(.system(size: 13))
                .padding(.trailing, 14)
            }
            .overlay(alignment: .trailing) { MovingLook(look: look, accent: profile.accentColor, isStill: isStill).padding(.trailing, Self.iconFromRight - MenuBarIcon.size.width / 2) }
            ZStack {
                window.frame(width: size.width * 0.6, height: size.height * 0.62).frame(maxHeight: .infinity, alignment: .top).padding(.top, 18)
                if !layout.isMenuBarOnly {
                    PillView(pill: pill, profile: profile, side: layout.pillPlace.alignment.horizontal)
                        .environment(\.pillSize, layout.pillSize)
                        .environment(\.isGlassAvailable, false)
                        .padding(PillWindow.gap)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: layout.pillPlace.alignment)
                }
            }
        }
    }

    private var window: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 7) { ForEach([Color.red, .yellow, .green], id: \.self) { Circle().fill($0.opacity(0.85)).frame(width: 11) } }
            ForEach([0.7, 0.88, 0.5], id: \.self) { share in
                GeometryReader { Capsule().fill(.primary.opacity(0.12)).frame(width: $0.size.width * share) }.frame(height: 10)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(.background, in: .rect(cornerRadius: 11))
        .shadow(color: .black.opacity(0.2), radius: 9, y: 5)
    }

    private func enlarged(_ look: MenuBarIcon.Look, _ name: String) -> some View {
        VStack(spacing: 2) {
            MovingLook(look: look, accent: profile.accentColor, isStill: isStill, scale: 2.6)
            Text(name).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .frame(width: Self.loupe.width, height: Self.loupe.height)
        .background { RoundedRectangle(cornerRadius: 13).fill(.background).overlay(alignment: .top) { Rectangle().fill(.background).frame(width: 12, height: 12).rotationEffect(.degrees(45)).offset(y: -5) }.compositingGroup().shadow(color: .black.opacity(0.28), radius: 9, y: 4) }
    }
}

extension Band.Form {
    var name: String {
        switch self {
        case .listening: "Listening"
        case .thinking: "Thinking"
        case .acting: "Acting"
        case .speaking: "Speaking"
        case .needsYou: "Needs you"
        case .paused: "Paused"
        case .muted: "Muted"
        case .problem: "Problem"
        }
    }
}

struct MovingLook: View {
    let look: MenuBarIcon.Look
    let accent: String
    let isStill: Bool
    var scale = 1.0
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isOnScreen) private var isOnScreen

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill || !look.moves || !isOnScreen)) { context in
            let seconds = isStill ? nil : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3_600)
            Canvas { canvas, _ in
                canvas.withCGContext { cg in
                    cg.scaleBy(x: scale, y: scale)
                    MenuBarIcon.draw(look, Accent(accent), isDark: scheme == .dark, at: seconds, level: Band.stillLevel, in: cg)
                }
            }
        }
        .frame(width: MenuBarIcon.size.width * scale, height: MenuBarIcon.size.height * scale)
    }
}

struct Landscape: View {
    private static let sky = (light: [0xC9D6DA, 0xF0DFCD], dark: [0x15242B, 0x3C3A42])
    private static let hills: [(light: Int, dark: Int, start: Double, curves: [[Double]])] = [
        (0xA9BDBD, 0x2C434A, 330, [[160, 250, 300, 300, 450, 330], [600, 360, 760, 250, 1000, 300]]),
        (0x7F9C9B, 0x213740, 410, [[200, 340, 330, 400, 520, 400], [710, 400, 820, 330, 1000, 390]]),
        (0x56777A, 0x182A32, 480, [[150, 440, 380, 500, 560, 470], [740, 440, 860, 440, 1000, 480]]),
        (0x37565C, 0x101D24, 550, [[240, 500, 400, 560, 640, 535], [880, 510, 900, 520, 1000, 545]]),
    ]
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let isDark = scheme == .dark
        Canvas { context, size in
            func color(_ hex: Int) -> Color { Color(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
            let area = CGRect(origin: .zero, size: size)
            context.fill(Path(area), with: .linearGradient(Gradient(colors: (isDark ? Self.sky.dark : Self.sky.light).map(color)), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.7)))
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x / 1_000 * size.width, y: y / 600 * size.height) }
            for hill in Self.hills {
                let path = Path { path in
                    path.move(to: point(0, hill.start))
                    for c in hill.curves { path.addCurve(to: point(c[4], c[5]), control1: point(c[0], c[1]), control2: point(c[2], c[3])) }
                    path.addLine(to: point(1_000, 600))
                    path.addLine(to: point(0, 600))
                    path.closeSubpath()
                }
                context.fill(path, with: .color(color(isDark ? hill.dark : hill.light)))
            }
        }
    }
}
