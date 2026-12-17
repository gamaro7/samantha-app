import AppKit
import SamanthaCore
import SamanthaSession
import SwiftUI

/// What the pill shows. Nil means it is hidden.
struct Pill: Equatable {
    enum Button: String { case stop = "Stop", skip = "Skip", carryOn = "Continue", raiseLimit = "Raise limit", connect = "Connect", signIn = "Sign in again", otherAI = "Other AI", dismiss = "Dismiss", unmute = "Unmute", retry = "Retry", openSettings = "Open Settings", otherShortcut = "Choose another" }

    var form: HerLine.Form
    var text = LiveText()
    var detail: String?
    var button: Button?
    /// Part of a download that is done.
    var fraction: Double?
    /// Shows a text field instead of text.
    var isTyping = false
    /// Shows two buttons to answer with.
    var question: Question?
    /// Which one it is. Two can read the same.
    var number = 0

    init(_ form: HerLine.Form, _ text: String, detail: String? = nil, button: Button? = nil, fraction: Double? = nil) {
        (self.form, self.text, self.detail, self.button, self.fraction) = (form, LiveText(final: text), detail, button, fraction)
    }

    init(hearing text: LiveText) { (form, self.text) = (.listening, text) }

    init(asking question: Question, number: Int = 0) {
        self.init(.needsYou, question.text, detail: question.needsHand ? "A spoken yes isn’t enough for this" : nil)
        (self.question, self.number) = (question, number)
    }

    init(_ notice: Session.Notice) {
        let button: Button = switch notice.remedy {
        case .dismiss: .dismiss
        case .raiseLimit: .raiseLimit
        case .connect: .connect
        case .signIn: .signIn
        case .otherAI: .otherAI
        }
        self.init(.problem, notice.text, button: button)
    }

    static let typing: Pill = { var pill = Pill(.paused, ""); pill.isTyping = true; return pill }()
}

struct PillView: View {
    let pill: Pill
    let profile: Profile
    var level: () -> Double = { 0.7 }
    var press: (Pill.Button) -> Void = { _ in }
    var type: (String?) -> Void = { _ in }
    var answer: (Bool, Int) -> Void = { _, _ in }

    @State private var typed = ""
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                HerLine(form: pill.form, level: level).foregroundStyle(accent)
                if pill.isTyping { field } else { words }
                if let button = pill.button {
                    Button(button.rawValue) { press(button) }.buttonStyle(PillButton())
                }
            }
            .padding(.init(top: 8, leading: 14, bottom: 8, trailing: pill.button == nil && !pill.isTyping ? 18 : 10))
            .frame(minHeight: 48)
            if let question = pill.question { QuestionView(question: question, accent: accent, answer: { answer($0, pill.number) }).id(pill.number) }
        }
        .font(.system(size: 15.5))
        .modifier(Glass())
        .frame(maxWidth: 480)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(profile.name)
    }

    private var accent: Color {
        let accent = Accent(profile.accentColor), shade = scheme == .dark ? accent.onDark : accent.onLight
        return Color(.sRGB, red: shade.red, green: shade.green, blue: shade.blue)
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
            if let detail = pill.detail { Text(detail).font(.system(size: 13)).foregroundStyle(.secondary) }
            if let fraction = pill.fraction {
                Capsule().fill(.primary.opacity(0.14)).frame(width: 260, height: 5)
                    .overlay(alignment: .leading) { Capsule().fill(accent).frame(width: max(5, 260 * min(fraction, 1))) }
                    .padding(.top, 5)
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
                .font(.system(size: 16))
                .frame(width: 290)
                .focused($isFocused)
                .onSubmit { type(typed) }
                .onExitCommand { type(nil) }
                .onAppear { isFocused = true }
            Button("Send") { type(typed) }.buttonStyle(PillButton()).disabled(typed.allSatisfy(\.isWhitespace))
        }
    }
}

/// What would be sent, and the two answers.
private struct QuestionView: View {
    let question: Question
    let accent: Color
    let answer: (Bool) -> Void

    @State private var isRunningOut = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let detail = question.detail {
                let text = Text(detail)
                    .font(.system(size: 15))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.init(top: 9, leading: 13, bottom: 9, trailing: 13))
                    .frame(maxWidth: .infinity, alignment: .leading)
                // Nobody should say yes to something they can't see, so all of it is there.
                ViewThatFits(in: .vertical) {
                    text
                    ScrollView { text }.scrollIndicators(.visible)
                }
                    .frame(maxHeight: 220)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(.primary.opacity(0.08), in: .rect(cornerRadius: 12))
            }
            HStack(spacing: 8) {
                button(question.no, false).background(.primary.opacity(0.11), in: .rect(cornerRadius: 11))
                button(question.yes, true).foregroundStyle(scheme == .dark ? .black : .white).background(accent, in: .rect(cornerRadius: 11))
            }
            // The time left to answer.
            Capsule().fill(.primary.opacity(0.14)).frame(height: 3)
                .overlay { Capsule().fill(accent).scaleEffect(x: isRunningOut ? 0 : 1, anchor: .leading) }
                .clipShape(.capsule)
                .accessibilityHidden(true)
                .onAppear { withAnimation(.linear(duration: 20)) { isRunningOut = true } }
        }
        .padding(.init(top: 2, leading: 14, bottom: 14, trailing: 14))
    }

    private func button(_ title: String, _ yes: Bool) -> some View {
        Button {
            // A question to the user can't be answered by Samantha's own clicks.
            guard NSApp.currentEvent?.cgEvent?.getIntegerValueField(.eventSourceUserData) != OwnInput.mark else { return }
            answer(yes)
        } label: {
            Text(title).font(.system(size: 15, weight: .medium)).lineLimit(1).frame(maxWidth: .infinity, minHeight: 36).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct PillButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(.primary.opacity(configuration.isPressed ? 0.2 : 0.11), in: .capsule)
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(.capsule)
    }
}

extension EnvironmentValues {
    /// False while drawing pictures.
    @Entry var isGlassAvailable = true
}

/// The pill's surface: glass, or a plain colour with Reduce Transparency on.
private struct Glass: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var isTransparencyReduced
    @Environment(\.isGlassAvailable) private var isGlassAvailable
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    func body(content: Content) -> some View {
        let background = Color(nsColor: .windowBackgroundColor)
        if isTransparencyReduced || !isGlassAvailable {
            content.background(shape.fill(background).shadow(color: .black.opacity(0.24), radius: 14, y: 8)).overlay(shape.strokeBorder(.separator))
        } else if #available(macOS 26, *) {
            // Tinted, so the words stay readable over any window.
            content.glassEffect(.regular.tint(background.opacity(0.6)), in: shape)
        } else {
            content.background(shape.fill(.regularMaterial).shadow(color: .black.opacity(0.24), radius: 14, y: 8))
                .overlay(shape.strokeBorder(.white.opacity(0.2)))
        }
    }
}
