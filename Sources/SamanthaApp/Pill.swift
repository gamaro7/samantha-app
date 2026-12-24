import AppKit
import SamanthaCore
import SamanthaSession
import SwiftUI

package struct Pill: Equatable {
    package enum Button: String { case raiseLimit = "Raise limit", connect = "Connect", changeKey = "Change key", addCredit = "Add credit", aiSettings = "AI Settings", dismiss = "Dismiss", unmute = "Unmute", disconnect = "Disconnect", retry = "Try again", allow = "Allow", useMacs = "Use the Mac’s", download = "Download", otherShortcut = "Choose another" }

    var form: Band.Form
    var text = LiveText()
    var detail: String?
    var button: Button?
    var fraction: Double?
    var isTyping = false
    var question: Question?
    var number = 0
    var answerBy: Date?
    var isAloud = true
    var isNews = false

    package init(_ form: Band.Form, _ text: String, detail: String? = nil, button: Button? = nil, fraction: Double? = nil) {
        (self.form, self.text, self.detail, self.button, self.fraction) = (form, LiveText(final: text).withoutLastDot(), detail, button, fraction)
    }

    init(hearing text: LiveText) { (form, self.text) = (.listening, text.withoutLastDot()) }

    init?(_ status: Session.Status, isSlow: Bool) {
        switch status.state {
        case .asleep: return nil
        case .listening, .needsYou: self.init(hearing: status.heard)
        case .thinking: self.init(status.steps.isEmpty ? .thinking : .acting, isSlow ? "Still waiting" : status.steps.last ?? "Thinking")
        case .acting: self.init(.acting, status.doing)
        case .paused: self.init(.paused, "Paused. \(status.isMuted ? "Type" : "Say") “continue”")
        case .speaking: self.init(.speaking, status.saying)
        }
    }

    package init(asking question: Question, number: Int = 0, answerBy: Date? = nil, isAloud: Bool = true) {
        self.init(.needsYou, question.text, detail: question.needsHand ? "A spoken yes isn’t enough for this" : nil)
        (self.question, self.number, self.answerBy, self.isAloud) = (question, number, answerBy, isAloud)
    }

    init(_ notice: Session.Notice) {
        let button: Button = switch notice.remedy {
        case .dismiss: .dismiss
        case .raiseLimit: .raiseLimit
        case .connect: .connect
        case .changeKey: .changeKey
        case .addCredit: .addCredit
        case .aiSettings: .aiSettings
        }
        self.init(.problem, notice.text, button: button)
    }

    package static let typing: Pill = { var pill = Pill(.paused, ""); pill.isTyping = true; return pill }()

    var message: String? { form == .listening && !text.isEmpty ? nil : text.text }

    var waitsForYou: Bool { isTyping || question != nil || button != nil }

    var mustShow: Bool {
        if let question { return question.needsHand || !question.isReadWhole || !isAloud }
        return isTyping || isNews || form == .problem || form == .speaking && !isAloud || (button != nil && button != .unmute)
    }

    var leavesByItself: Bool { mustShow && question == nil && !isTyping }

    var leavesIconAlone: Bool { button == .disconnect }

    static func phone(_ name: String, since: Date) -> Pill {
        Pill(.speaking, "Device connected", detail: "\(name), since \(since.formatted(date: .omitted, time: .shortened))", button: .disconnect)
    }

    static func updated(to version: String) -> Pill {
        var pill = Pill(.speaking, "Updated to \(version)")
        pill.isNews = true
        return pill
    }

    private static let answerSeconds = Session.Waits().answer.milliseconds / 1_000

    func timeLeft(at date: Date) -> Double { answerBy.map { min(1, max(0, $0.timeIntervalSince(date) / Self.answerSeconds)) } ?? 1 }

    @MainActor static var isPressedByHer: Bool { NSApp.currentEvent?.cgEvent?.getIntegerValueField(.eventSourceUserData) == OwnInput.mark }
}

extension LiveText {
    var shown: Text {
        let (sure, open) = (settled.joined(separator: " "), changing.joined(separator: " "))
        return Text("\(Text(sure))\(Text(sure.isEmpty || open.isEmpty ? "" : " "))\(Text(open).foregroundStyle(.primary.opacity(0.5)))")
    }
}

struct PillView: View {
    let pill: Pill
    let profile: Profile
    var side = HorizontalAlignment.center
    var hangsAt: Double?
    var level: @Sendable () -> Double = { Band.stillLevel }
    var press: (Pill.Button) -> Void = { _ in }
    var type: (String?) -> Void = { _ in }
    var answer: (Bool, Int) -> Void = { _, _ in }
    var drew: (CGRect) -> Void = { _ in }

    nonisolated static let stage = "stage"
    static let changeSeconds = 0.35
    @State private var typed = ""
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.pillSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: size.space(12)) {
                HerLine(form: pill.form, accent: accent, level: level).id(pill.form).transition(.opacity)
                if pill.isTyping { field.transition(change) } else { words.id(pill.message).transition(change) }
                if let button = pill.button {
                    Button(button.rawValue) { press(button) }.buttonStyle(PillButton())
                }
            }
            .padding(.init(top: size.space(8), leading: size.space(14), bottom: size.space(8), trailing: size.space(pill.button == nil && !pill.isTyping ? 18 : 10)))
            .frame(minHeight: size.space(48))
            .fixedSize(horizontal: false, vertical: true)
            if let question = pill.question { QuestionView(pill: pill, question: question, accent: accent, answer: { answer($0, pill.number) }).id(pill.number).transition(change) }
        }
        .font(.system(size: size.text(15.5)))
        .modifier(Glass())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.stage)) } action: { drew($0) }
        .modifier(Seat(widest: size.space(480), side: side, hangsAt: hangsAt))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(profile.name)
    }

    private var accent: Color { Color(profile: profile.accentColor) }

    private var change: AnyTransition {
        isStill ? .opacity : .asymmetric(
            insertion: AnyTransition(.blurReplace).animation(.smooth(duration: Self.changeSeconds - 0.1).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.1)))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            if pill.text.isEmpty {
                Text("Listening").foregroundStyle(.secondary)
            } else {
                pill.text.shown
                    .lineLimit(5)
                    .truncationMode(.head)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = pill.detail { Text(detail).font(.system(size: size.text(13))).foregroundStyle(.secondary) }
            if let fraction = pill.fraction {
                let width = size.space(260), height = size.space(5)
                Capsule().fill(.primary.opacity(0.14)).frame(width: width, height: height)
                    .overlay(alignment: .leading) { Capsule().fill(accent).frame(width: max(height, width * min(fraction, 1))) }
                    .padding(.top, height)
                    .accessibilityElement()
                    .accessibilityLabel("Downloaded")
                    .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
            }
        }
    }

    private func send() {
        type(typed)
        typed = ""
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField("Ask \(profile.name)", text: $typed)
                .textFieldStyle(.plain)
                .frame(width: size.space(290))
                .onSubmit(send)
                .onExitCommand { type(nil) }
                .onAppear { typed = "" }
            Button("Send", action: send).buttonStyle(PillButton()).disabled(typed.allSatisfy(\.isWhitespace))
        }
    }
}

struct QuestionView: View {
    let pill: Pill
    let question: Question
    let accent: Color
    let answer: (Bool) -> Void

    @Environment(\.pillSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: size.space(12)) {
            if let detail = question.detail {
                let text = Text(detail)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.init(top: size.space(9), leading: size.space(13), bottom: size.space(9), trailing: size.space(13)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text }.scrollIndicators(.visible)
                }
                    .frame(maxHeight: 220)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(.primary.opacity(0.08), in: .rect(cornerRadius: size.space(12)))
            }
            HStack(spacing: 8) {
                button(question.no, false).background(.primary.opacity(0.11), in: .rect(cornerRadius: size.space(11)))
                button(question.yes, true).foregroundStyle(.white).background(accent, in: .rect(cornerRadius: size.space(11)))
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: pill.answerBy == nil)) { timeline in
                Capsule().fill(.primary.opacity(0.14)).frame(height: 3)
                    .overlay { Capsule().fill(accent).scaleEffect(x: pill.timeLeft(at: timeline.date), anchor: .leading) }
                    .clipShape(.capsule)
            }
            .accessibilityHidden(true)
        }
        .padding(.init(top: size.space(2), leading: size.space(14), bottom: size.space(14), trailing: size.space(14)))
    }

    private func button(_ title: String, _ yes: Bool) -> some View {
        Button {
            guard !Pill.isPressedByHer else { return }
            answer(yes)
        } label: {
            Text(title).fontWeight(.medium).lineLimit(1).frame(maxWidth: .infinity, minHeight: size.space(36)).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct PillButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.pillSize) private var size

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size.text(14), weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, size.space(12))
            .frame(minHeight: size.space(32))
            .background(.primary.opacity(configuration.isPressed ? 0.2 : 0.11), in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(.capsule)
    }
}

private struct Seat: ViewModifier {
    let widest: Double
    let side: HorizontalAlignment
    let hangsAt: Double?

    func body(content: Content) -> some View {
        if let hangsAt { Hang(at: hangsAt, widest: widest) { content } } else { content.frame(maxWidth: widest, alignment: Alignment(horizontal: side, vertical: .center)) }
    }
}

struct Hang: Layout {
    let at: Double
    let widest: Double

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? widest
        return CGSize(width: width, height: subviews.map { $0.sizeThatFits(room(width)).height }.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let size = subview.sizeThatFits(room(bounds.width))
            subview.place(at: CGPoint(x: bounds.minX + Self.start(of: size.width, under: at, in: bounds.width), y: bounds.minY), proposal: ProposedViewSize(size))
        }
    }

    private func room(_ width: Double) -> ProposedViewSize { ProposedViewSize(width: min(widest, width), height: nil) }

    static func start(of width: Double, under at: Double, in room: Double) -> Double { max(0, min(at - width / 2, room - width)) }
}

extension EnvironmentValues {
    @Entry var isGlassAvailable = true
}

private struct Glass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced
    @Environment(\.isGlassAvailable) private var isGlassAvailable
    @Environment(\.pillSize) private var size

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: size.space(24), style: .continuous)
        let background = Color(nsColor: .windowBackgroundColor), content = content.clipShape(shape)
        if isTransparencyReduced || !isGlassAvailable {
            content.background(shape.fill(background).shadow(color: .black.opacity(0.24), radius: 14, y: 8)).overlay(shape.strokeBorder(.separator))
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular.tint(background.opacity(0.6)), in: shape)
        } else {
            content.background(shape.fill(.regularMaterial).shadow(color: .black.opacity(0.24), radius: 14, y: 8))
                .overlay(shape.strokeBorder(.white.opacity(0.2)))
        }
    }
}
