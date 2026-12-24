import SamanthaCore
import SwiftUI

@MainActor
package enum Diagrams {
    package static func states(_ profile: Profile) -> Data? { Pictures.png(StatesDiagram(red: Red(profile)), scale: 2) }
}

private struct Red {
    let bright: Color, ground: Color, deep: Color

    init(_ profile: Profile) {
        let ground = Backdrop.color(profile.accentColor)
        (bright, self.ground, deep) = (Color(profile: profile.accentColor), Color(nsColor: ground), Color(nsColor: ground.blended(withFraction: 0.38, of: .black) ?? ground))
    }

    func fill(_ area: CGRect, corner: CGFloat, in context: GraphicsContext) {
        let shape = Path(roundedRect: area, cornerRadius: corner, style: .continuous)
        context.fill(shape, with: .linearGradient(Gradient(colors: [ground, deep]), startPoint: CGPoint(x: area.midX, y: area.minY), endPoint: CGPoint(x: area.midX, y: area.maxY)))
        context.fill(shape, with: .radialGradient(
            Gradient(colors: [bright.opacity(0.6), bright.opacity(0)]), center: CGPoint(x: area.minX + area.width * 0.3, y: area.minY), startRadius: 0, endRadius: area.width * 0.7))
    }
}

private enum Mark {
    case form(Band.Form)
    case symbol(String)
}

private struct MarkView: View {
    let mark: Mark
    let red: Red

    var body: some View {
        switch mark {
        case .form(let form):
            HerLine(form: form, accent: red.bright).environment(\.pillSize, .small).environment(\.holdsStill, true)
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 19, weight: .semibold)).foregroundStyle(red.bright)
        }
    }
}

private struct Arrow {
    let path: Path
    let tip: CGPoint
    let toward: CGPoint

    static func straight(_ from: CGPoint, _ to: CGPoint) -> Arrow {
        Arrow(path: Path { $0.addLines([from, to]) }, tip: to, toward: from)
    }

    static func curve(_ from: CGPoint, _ one: CGPoint, _ two: CGPoint, _ to: CGPoint) -> Arrow {
        Arrow(path: Path { $0.move(to: from); $0.addCurve(to: to, control1: one, control2: two) }, tip: to, toward: two)
    }

    func draw(in context: GraphicsContext) {
        let style = StrokeStyle(lineWidth: 2.7, lineCap: .round, lineJoin: .round)
        context.stroke(path, with: .color(Her.line), style: style)
        let angle = atan2(tip.y - toward.y, tip.x - toward.x)
        context.stroke(Path { head in
            head.addLines([
                CGPoint(x: tip.x - 10 * cos(angle - 0.5), y: tip.y - 10 * sin(angle - 0.5)), tip,
                CGPoint(x: tip.x - 10 * cos(angle + 0.5), y: tip.y - 10 * sin(angle + 0.5)),
            ])
        }, with: .color(Her.line), style: style)
    }
}

private struct Tag: View {
    let text: String, red: Red

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Her.line)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(red.deep))
            .fixedSize()
    }
}

private struct Caption: View {
    let title: String, text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 30, weight: .bold))
            Text(text).font(.system(size: 16, weight: .medium)).opacity(0.92).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Her.line)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatesDiagram: View {
    private static let size = CGSize(width: 1_140, height: 640)
    private static let chip = CGSize(width: 168, height: 52)
    private static let asleep = CGPoint(x: 124, y: 150), listening = CGPoint(x: 412, y: 150), thinking = CGPoint(x: 740, y: 150)
    private static let speaking = CGPoint(x: 412, y: 390), acting = CGPoint(x: 740, y: 390), asking = CGPoint(x: 1_016, y: 390)
    private static let paused = CGPoint(x: 740, y: 570)

    let red: Red

    private let states: [(Mark, String, CGPoint)] = [
        (.symbol("moon.zzz"), "Asleep", asleep), (.form(.listening), "Listening", listening), (.form(.thinking), "Thinking", thinking),
        (.form(.speaking), "Speaking", speaking), (.form(.acting), "Acting", acting), (.form(.needsYou), "Asks you", asking),
        (.form(.paused), "Paused", paused),
    ]

    private let tags: [(String, CGPoint)] = [
        ("“Hey Samantha”, or ⌃⌥ Space", CGPoint(x: 268, y: 104)), ("“Goodbye”, or quiet", CGPoint(x: 268, y: 196)),
        ("an instant command", CGPoint(x: 456, y: 50)), ("you pause", CGPoint(x: 576, y: 150)), ("a task", CGPoint(x: 740, y: 270)),
        ("an answer", CGPoint(x: 576, y: 270)), ("done", CGPoint(x: 576, y: 390)), ("something risky", CGPoint(x: 878, y: 340)),
        ("your yes", CGPoint(x: 878, y: 440)), ("you use the mouse or keys", CGPoint(x: 600, y: 480)), ("“Continue”", CGPoint(x: 822, y: 480)),
    ]

    private static var arrows: [Arrow] {
        let (w, h) = (chip.width / 2, chip.height / 2)
        return [
            .straight(CGPoint(x: asleep.x + w, y: asleep.y - 12), CGPoint(x: listening.x - w, y: listening.y - 12)),
            .straight(CGPoint(x: listening.x - w, y: listening.y + 12), CGPoint(x: asleep.x + w, y: asleep.y + 12)),
            .curve(CGPoint(x: listening.x + 18, y: listening.y - h), CGPoint(x: listening.x + 4, y: 64), CGPoint(x: listening.x + 92, y: 64),
                   CGPoint(x: listening.x + 70, y: listening.y - h)),
            .straight(CGPoint(x: listening.x + w, y: listening.y), CGPoint(x: thinking.x - w, y: thinking.y)),
            .straight(CGPoint(x: thinking.x, y: thinking.y + h), CGPoint(x: acting.x, y: acting.y - h)),
            .straight(CGPoint(x: thinking.x - 50, y: thinking.y + h), CGPoint(x: speaking.x + 50, y: speaking.y - h)),
            .straight(CGPoint(x: acting.x - w, y: acting.y), CGPoint(x: speaking.x + w, y: speaking.y)),
            .straight(CGPoint(x: speaking.x, y: speaking.y - h), CGPoint(x: listening.x, y: listening.y + h)),
            .straight(CGPoint(x: acting.x + w, y: acting.y - 12), CGPoint(x: asking.x - w, y: asking.y - 12)),
            .straight(CGPoint(x: asking.x - w, y: asking.y + 12), CGPoint(x: acting.x + w, y: acting.y + 12)),
            .straight(CGPoint(x: acting.x - 22, y: acting.y + h), CGPoint(x: paused.x - 22, y: paused.y - h)),
            .straight(CGPoint(x: paused.x + 22, y: paused.y - h), CGPoint(x: acting.x + 22, y: acting.y + h)),
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                red.fill(CGRect(origin: .zero, size: size), corner: 32, in: context)
                for arrow in Self.arrows { arrow.draw(in: context) }
            }
            ForEach(tags.indices, id: \.self) { Tag(text: tags[$0].0, red: red).position(tags[$0].1) }
            Caption(title: "Her states", text: "Her icon shows each one with its own line.").frame(width: 360).position(x: 226, y: 548)
            ForEach(states.indices, id: \.self) { index in
                let (mark, name, place) = states[index]
                HStack(spacing: 12) {
                    MarkView(mark: mark, red: red).frame(width: 50, height: 24)
                    Text(name).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color(white: 0.13))
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .frame(width: Self.chip.width, height: Self.chip.height)
                .background(Capsule().fill(Her.line).shadow(color: .black.opacity(0.22), radius: 10, y: 5))
                .position(place)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }
}
