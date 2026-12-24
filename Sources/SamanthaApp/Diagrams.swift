import SwiftUI

@MainActor
package enum Diagrams {
    package static func states() -> Data? { Pictures.png(StatesDiagram(), scale: 2) }
    package static func howItWorks() -> Data? { Pictures.png(HowItWorksDiagram(), scale: 2) }
    package static func howSheSees() -> Data? { Pictures.png(SeeingDiagram(), scale: 2) }
}

private enum Mark {
    case form(Band.Form)
    case symbol(String)
}

private struct MarkView: View {
    let mark: Mark

    var body: some View {
        switch mark {
        case .form(let form):
            HerLine(form: form, accent: Her.ember).environment(\.pillSize, .small).environment(\.holdsStill, true)
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 19, weight: .semibold)).foregroundStyle(Her.ember)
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
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(Her.line)
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color(red: 0.55, green: 0.14, blue: 0.12).opacity(0.72)))
            .fixedSize()
    }
}

private struct Caption: View {
    let title: String?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if let title { Text(title).font(.system(size: 30, weight: .bold)) }
            Text(text).font(.system(size: 16, weight: .medium)).opacity(0.92).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Her.line)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Card: View {
    let symbol: String, title: String, detail: String?
    let size: CGSize

    var body: some View {
        VStack(spacing: 3) {
            MarkView(mark: .symbol(symbol))
            Text(title).font(.system(size: 15.5, weight: .semibold)).foregroundStyle(Color(white: 0.13))
            if let detail { Text(detail).font(.system(size: 12.5)).foregroundStyle(Color(white: 0.4)) }
        }
        .frame(width: size.width, height: size.height)
        .background(Sheet(radius: 18))
    }
}

private struct Sheet: View {
    let radius: CGFloat

    var body: some View { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.white).shadow(color: Her.ember.opacity(0.45), radius: 12, y: 6) }
}

private struct StatesDiagram: View {
    private static let size = CGSize(width: 1_140, height: 640)
    private static let chip = CGSize(width: 168, height: 52)
    private static let asleep = CGPoint(x: 124, y: 150), listening = CGPoint(x: 412, y: 150), thinking = CGPoint(x: 740, y: 150)
    private static let speaking = CGPoint(x: 412, y: 390), acting = CGPoint(x: 740, y: 390), asking = CGPoint(x: 1_016, y: 390)
    private static let paused = CGPoint(x: 740, y: 570)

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
                let area = CGRect(origin: .zero, size: size)
                Her.ground(context, Path(roundedRect: area, cornerRadius: 32, style: .continuous), area)
                for arrow in Self.arrows { arrow.draw(in: context) }
            }
            ForEach(tags.indices, id: \.self) { Tag(text: tags[$0].0).position(tags[$0].1) }
            Caption(title: "Her states", text: "Her icon shows each one with its own line.").frame(width: 300).position(x: 196, y: 548)
            ForEach(states.indices, id: \.self) { index in
                let (mark, name, place) = states[index]
                HStack(spacing: 12) {
                    MarkView(mark: mark).frame(width: 50, height: 24)
                    Text(name).font(.system(size: 18, weight: .semibold)).foregroundStyle(Color(white: 0.13))
                    Spacer(minLength: 0)
                }
                .padding(.leading, 14)
                .frame(width: Self.chip.width, height: Self.chip.height)
                .background(Capsule().fill(.white).shadow(color: Her.ember.opacity(0.45), radius: 12, y: 6))
                .position(place)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }
}

private struct HowItWorksDiagram: View {
    private static let size = CGSize(width: 1_400, height: 660)
    private static let mac = CGRect(x: 20, y: 20, width: 1_080, height: 620)
    private static let ai = CGRect(x: 900, y: 70, width: 180, height: 520)
    private static let cloud = CGRect(x: 1_150, y: 190, width: 230, height: 280)
    private static let card = CGSize(width: 144, height: 88)
    nonisolated private static let columns: [CGFloat] = [114, 298, 482, 666]
    private static let crossing = (columns[3] + card.width / 2 + ai.minX) / 2
    nonisolated private static let rows: [CGFloat] = [126, 268, 424, 566]

    private struct Part {
        let symbol: String, title: String, detail: String?
        let column: Int, row: Int
        var center: CGPoint { CGPoint(x: HowItWorksDiagram.columns[column], y: HowItWorksDiagram.rows[row]) }
    }

    private let parts = [
        Part(symbol: "macwindow", title: "The screen", detail: "a picture and searches", column: 3, row: 0),
        Part(symbol: "mic", title: "Microphone", detail: nil, column: 0, row: 1),
        Part(symbol: "waveform", title: "Voice detector", detail: "Silero", column: 1, row: 1),
        Part(symbol: "text.quote", title: "Parakeet", detail: "speech to text", column: 2, row: 1),
        Part(symbol: "bolt", title: "Instant?", detail: "one whole command", column: 3, row: 1),
        Part(symbol: "square.grid.2x2", title: "Your apps", detail: nil, column: 2, row: 2),
        Part(symbol: "checkmark.shield", title: "Safety gate", detail: "asks you first", column: 3, row: 2),
        Part(symbol: "speaker.wave.2", title: "Speaker", detail: nil, column: 2, row: 3),
        Part(symbol: "quote.bubble", title: "Kokoro", detail: "text to speech", column: 3, row: 3),
    ]

    private let crossings: [(String, CGFloat)] = [
        ("the screen,\nwhen it’s needed", rows[0]), ("anything else,\nas text, with the app\nand her notes", rows[1]), ("steps to take", rows[2]), ("words to say", rows[3]),
    ]

    private static var arrows: [Arrow] {
        let (w, h) = (card.width / 2, card.height / 2)
        func at(_ column: Int, _ row: Int) -> CGPoint { CGPoint(x: columns[column], y: rows[row]) }
        var arrows: [Arrow] = (0..<3).map { .straight(CGPoint(x: at($0, 1).x + w, y: rows[1]), CGPoint(x: at($0 + 1, 1).x - w, y: rows[1])) }
        arrows.append(.straight(CGPoint(x: columns[3], y: rows[1] + h), CGPoint(x: columns[3], y: rows[2] - h)))
        arrows.append(.straight(CGPoint(x: columns[3] - w, y: rows[2]), CGPoint(x: columns[2] + w, y: rows[2])))
        arrows.append(.straight(CGPoint(x: columns[3] - w, y: rows[3]), CGPoint(x: columns[2] + w, y: rows[3])))
        for row in 0..<2 { arrows.append(.straight(CGPoint(x: columns[3] + w, y: rows[row]), CGPoint(x: ai.minX, y: rows[row]))) }
        for row in 2..<4 { arrows.append(.straight(CGPoint(x: ai.minX, y: rows[row]), CGPoint(x: columns[3] + w, y: rows[row]))) }
        return arrows
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                let area = CGRect(origin: .zero, size: size)
                context.fill(Path(roundedRect: area, cornerRadius: 32, style: .continuous), with: .linearGradient(
                    Gradient(colors: [Color(red: 0.21, green: 0.23, blue: 0.28), Color(red: 0.12, green: 0.13, blue: 0.17)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                Her.ground(context, Path(roundedRect: Self.mac, cornerRadius: 24, style: .continuous), Self.mac)
                let cloud = Path(roundedRect: Self.cloud, cornerRadius: 22, style: .continuous)
                context.fill(cloud, with: .color(.white.opacity(0.07)))
                context.stroke(cloud, with: .color(.white.opacity(0.16)), lineWidth: 1.2)
                for arrow in Self.arrows { arrow.draw(in: context) }
            }
            Caption(title: "On your Mac", text: "Your voice goes nowhere else.\nWith a model on your Mac, it all stays.").frame(width: 330).position(x: 220, y: 118)
            Caption(title: nil, text: "Every step passes the safety gate.\nDeleting and paying always wait\nfor your yes.")
                .frame(width: 330).position(x: 220, y: 506)
            Tag(text: "an instant command").position(x: Self.columns[3], y: (Self.rows[1] + Self.rows[2]) / 2)
            ForEach(crossings.indices, id: \.self) { index in
                Text(crossings[index].0)
                    .font(.system(size: 14.5, weight: .medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Her.line)
                    .fixedSize()
                    .frame(width: 168, height: 60, alignment: .bottom)
                    .position(x: Self.crossing, y: crossings[index].1 - 42)
            }
            VStack(spacing: 10) {
                Image(systemName: "cpu").font(.system(size: 34, weight: .medium)).foregroundStyle(Her.ember)
                Text("Your AI").font(.system(size: 24, weight: .bold)).foregroundStyle(Color(white: 0.13))
                Text("a model on your Mac").font(.system(size: 15, weight: .medium)).foregroundStyle(Color(white: 0.4))
                Text("Ollama, LM Studio\nor llama.cpp").font(.system(size: 13.5)).multilineTextAlignment(.center).foregroundStyle(Color(white: 0.4))
            }
            .frame(width: Self.ai.width, height: Self.ai.height)
            .background(Sheet(radius: 22))
            .position(x: Self.ai.midX, y: Self.ai.midY)
            Tag(text: "or").position(x: (Self.ai.maxX + Self.cloud.minX) / 2, y: Self.ai.midY)
            VStack(spacing: 10) {
                Image(systemName: "cloud").font(.system(size: 34, weight: .medium))
                Text("Or in the cloud").font(.system(size: 22, weight: .bold))
                Text("Claude, DeepSeek\nor OpenAI").font(.system(size: 15, weight: .medium)).multilineTextAlignment(.center).opacity(0.75)
                Text("with your own key.\nThen what goes to\nyour AI leaves your Mac").font(.system(size: 13.5, weight: .medium))
                    .multilineTextAlignment(.center).opacity(0.6).padding(.top, 4)
            }
            .foregroundStyle(.white)
            .position(x: Self.cloud.midX, y: Self.cloud.midY)
            ForEach(parts.indices, id: \.self) { index in
                let part = parts[index]
                Card(symbol: part.symbol, title: part.title, detail: part.detail, size: Self.card).position(part.center)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }
}

private struct SeeingDiagram: View {
    private static let size = CGSize(width: 1_140, height: 700)
    private static let picture = CGRect(x: 398, y: 92, width: 300, height: 250), tree = CGRect(x: 742, y: 92, width: 358, height: 250)
    private static let card = CGSize(width: 176, height: 96), row: CGFloat = 486
    private static let columns: [CGFloat] = [128, 349, 570, 791, 1_012]

    private let steps = [
        ("eye", "Look", "the picture and the tree"), ("cpu", "Your AI", "“Press number 2.”"), ("checkmark.shield", "Safety gate", "It’s Send. Allowed?"),
        ("cursorarrow.click", "Press", "right in the app"), ("hourglass", "Wait", "until the window answers"),
    ]

    private static var arrows: [Arrow] {
        let half = card.width / 2, low = row + card.height / 2
        return zip(columns, columns.dropFirst()).map { .straight(CGPoint(x: $0 + half, y: row), CGPoint(x: $1 - half, y: row)) } + [
            .curve(CGPoint(x: columns[4], y: low), CGPoint(x: columns[4], y: low + 92), CGPoint(x: columns[0], y: low + 92), CGPoint(x: columns[0], y: low)),
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Canvas { context, size in
                let area = CGRect(origin: .zero, size: size)
                Her.ground(context, Path(roundedRect: area, cornerRadius: 32, style: .continuous), area)
                for arrow in Self.arrows { arrow.draw(in: context) }
            }
            Caption(title: "How she sees", text: "macOS lists the buttons, fields and links\nin a window, with their names and places:\nthe accessibility tree.\n\nThat’s how she knows what she clicks.")
                .frame(width: 320).position(x: 200, y: 217)
            Tag(text: "a picture").position(x: Self.picture.midX, y: 58)
            Tag(text: "the accessibility tree").position(x: Self.tree.midX, y: 58)
            chat.frame(width: Self.picture.width, height: Self.picture.height).background(Sheet(radius: 18)).position(x: Self.picture.midX, y: Self.picture.midY)
            list.frame(width: Self.tree.width, height: Self.tree.height).background(Sheet(radius: 18)).position(x: Self.tree.midX, y: Self.tree.midY)
            ForEach(steps.indices, id: \.self) { index in
                Card(symbol: steps[index].0, title: steps[index].1, detail: steps[index].2, size: Self.card).position(x: Self.columns[index], y: Self.row)
            }
            Tag(text: "again, until it’s done").position(x: Self.size.width / 2, y: Self.row + Self.card.height / 2 + 40)
            Text("Something the tree doesn’t list, like a drawing, she clicks in the picture.")
                .font(.system(size: 16, weight: .medium)).foregroundStyle(Her.line.opacity(0.92)).position(x: Self.size.width / 2, y: 650)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .environment(\.colorScheme, .light)
    }

    private var chat: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(Color(white: 0.84)).frame(width: 11, height: 11) }
                Spacer()
                Text("Amy").font(.system(size: 15.5, weight: .semibold))
                Spacer()
                Color.clear.frame(width: 47, height: 11)
            }
            Text("Are you close?").padding(.horizontal, 13).padding(.vertical, 9).background(Capsule().fill(Color(white: 0.93)))
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Text("On my way").frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 13).padding(.vertical, 9)
                    .background(Capsule().stroke(Color(white: 0.8), lineWidth: 1.2))
                Text("Send").fontWeight(.semibold).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 9).background(Capsule().fill(Her.ember))
            }
        }
        .font(.system(size: 15))
        .foregroundStyle(Color(white: 0.13))
        .padding(18)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 6) {
            line("window", "Amy", depth: 0)
            line("text", "Are you close?", depth: 1)
            line("text field", "Message", depth: 1, number: 1)
            line("button", "Send", depth: 1, number: 2, isChosen: true)
        }
        .padding(16)
    }

    private func line(_ role: String, _ name: String, depth: CGFloat, number: Int? = nil, isChosen: Bool = false) -> some View {
        HStack(spacing: 9) {
            if let number { Text("\(number)").fontWeight(.bold).frame(width: 26, height: 26).background(Circle().fill(isChosen ? .white : Color(white: 0.92))).foregroundStyle(Her.ember) }
            Text(role).foregroundStyle(isChosen ? .white.opacity(0.85) : Color(white: 0.45))
            Text(name).fontWeight(.semibold).foregroundStyle(isChosen ? .white : Color(white: 0.13))
            Spacer(minLength: 0)
        }
        .font(.system(size: 16))
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(isChosen ? Her.ember : .clear))
        .padding(.leading, depth * 22)
    }
}
