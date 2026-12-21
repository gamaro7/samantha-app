import AppKit
import SamanthaCore
import SamanthaSession
import SwiftUI

package struct Pill: Equatable {
    enum Button: String { case raiseLimit = "Raise limit", connect = "Connect", changeKey = "Change key", addCredit = "Add credit", aiSettings = "AI Settings", dismiss = "Dismiss", unmute = "Unmute", retry = "Try again", allow = "Allow", otherShortcut = "Choose another" }

    var form: Band.Form
    var text = LiveText()
    var detail: String?
    var button: Button?
    var fraction: Double?
    var isTyping = false
    var question: Question?
    var number = 0
    var answerBy: Date?

    init(_ form: Band.Form, _ text: String, detail: String? = nil, button: Button? = nil, fraction: Double? = nil) {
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

    package init(asking question: Question, number: Int = 0, answerBy: Date? = nil) {
        self.init(.needsYou, question.text, detail: question.needsHand ? "A spoken yes isn’t enough for this" : nil)
        (self.question, self.number, self.answerBy) = (question, number, answerBy)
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

    static let typing: Pill = { var pill = Pill(.paused, ""); pill.isTyping = true; return pill }()

    var message: String? { form == .listening && !text.isEmpty ? nil : text.text }

    var waitsForYou: Bool { isTyping || question != nil || button != nil }
}

struct PillView: View {
    let pill: Pill
    let profile: Profile
    var level: () -> Double = { 0.7 }
    var press: (Pill.Button) -> Void = { _ in }
    var type: (String?) -> Void = { _ in }
    var answer: (Bool, Int) -> Void = { _, _ in }
    var drew: (CGRect) -> Void = { _ in }

    static let stage = "stage"
    static let changeSeconds = 0.35
    @State private var typed = ""
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isStill

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                HerLine(form: pill.form, ink: accent, level: level).id(pill.form).transition(.opacity)
                if pill.isTyping { field.transition(change) } else { words.id(pill.message).transition(change) }
                if let button = pill.button {
                    Button(button.rawValue) { press(button) }.buttonStyle(PillButton())
                }
            }
            .padding(.init(top: 6, leading: 11, bottom: 6, trailing: pill.button == nil && !pill.isTyping ? 14 : 7))
            .frame(minHeight: 34)
            .fixedSize(horizontal: false, vertical: true)
            if let question = pill.question { QuestionView(question: question, answerBy: pill.answerBy, accent: accent, answer: { answer($0, pill.number) }).id(pill.number).transition(change) }
        }
        .font(.system(size: 13))
        .modifier(Glass())
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.stage)) } action: { drew($0) }
        .frame(maxWidth: 340)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(profile.name)
    }

    private var accent: Color { Color(profile: profile.accentColor, scheme) }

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
                let settled = pill.text.settled.joined(separator: " "), changing = pill.text.changing.joined(separator: " ")
                Text("\(Text(settled))\(Text(settled.isEmpty || changing.isEmpty ? "" : " "))\(Text(changing).foregroundStyle(.primary.opacity(0.5)))")
                    .lineLimit(5)
                    .truncationMode(.head)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let detail = pill.detail { Text(detail).font(.system(size: 11)).foregroundStyle(.secondary) }
            if let fraction = pill.fraction {
                Capsule().fill(.primary.opacity(0.14)).frame(width: 200, height: 4)
                    .overlay(alignment: .leading) { Capsule().fill(accent).frame(width: max(4, 200 * min(fraction, 1))) }
                    .padding(.top, 4)
                    .accessibilityElement()
                    .accessibilityLabel("Downloaded")
                    .accessibilityValue(Text(fraction, format: .percent.precision(.fractionLength(0))))
            }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField("Ask \(profile.name)", text: $typed)
                .textFieldStyle(.plain)
                .frame(width: 210)
                .focused($isFocused)
                .onSubmit { type(typed) }
                .onExitCommand { type(nil) }
                .onAppear { (typed, isFocused) = ("", true) }
            Button("Send") { type(typed) }.buttonStyle(PillButton()).disabled(typed.allSatisfy(\.isWhitespace))
        }
    }
}

private struct QuestionView: View {
    let question: Question
    let answerBy: Date?
    let accent: Color
    let answer: (Bool) -> Void

    private static let answerTime = Session.Waits().answer.milliseconds / 1_000
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let detail = question.detail {
                let text = Text(detail)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.init(top: 6, leading: 10, bottom: 6, trailing: 10))
                    .frame(maxWidth: .infinity, alignment: .leading)
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text }.scrollIndicators(.visible)
                }
                    .frame(maxHeight: 220)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(.primary.opacity(0.08), in: .rect(cornerRadius: 9))
            }
            HStack(spacing: 8) {
                button(question.no, false).background(.primary.opacity(0.11), in: .rect(cornerRadius: 8))
                button(question.yes, true).foregroundStyle(scheme == .dark ? .black : .white).background(accent, in: .rect(cornerRadius: 8))
            }
            TimelineView(.animation(minimumInterval: 1 / 30, paused: answerBy == nil)) { timeline in
                let left = answerBy.map { min(1, max(0, $0.timeIntervalSince(timeline.date) / Self.answerTime)) } ?? 1
                Capsule().fill(.primary.opacity(0.14)).frame(height: 3)
                    .overlay { Capsule().fill(accent).scaleEffect(x: left, anchor: .leading) }
                    .clipShape(.capsule)
            }
            .accessibilityHidden(true)
        }
        .padding(.init(top: 1, leading: 11, bottom: 11, trailing: 11))
    }

    private func button(_ title: String, _ yes: Bool) -> some View {
        Button {
            guard NSApp.currentEvent?.cgEvent?.getIntegerValueField(.eventSourceUserData) != OwnInput.mark else { return }
            answer(yes)
        } label: {
            Text(title).fontWeight(.medium).lineLimit(1).frame(maxWidth: .infinity, minHeight: 27).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct PillButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 9)
            .frame(minHeight: 22)
            .background(.primary.opacity(configuration.isPressed ? 0.2 : 0.11), in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(.capsule)
    }
}

extension EnvironmentValues {
    @Entry var isGlassAvailable = true
}

private struct Glass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced
    @Environment(\.isGlassAvailable) private var isGlassAvailable
    private let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)

    func body(content: Content) -> some View {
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
