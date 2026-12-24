import SamanthaCore
import SwiftUI

struct ProfileEditor: View {
    let model: AppModel
    let original: Profile
    var isNew = false

    @State private var draft: Profile
    @State private var callsYou: String
    @State private var problem: String?
    @State private var isPlaying = false
    @State private var isDeleting = false
    @State private var isResetting = false
    @Environment(\.dismiss) private var dismiss

    init(model: AppModel, original: Profile, isNew: Bool = false, wakePhrase: String? = nil) {
        (self.model, self.original, self.isNew) = (model, original, isNew)
        var draft = original
        if let wakePhrase { draft.wakePhrase = wakePhrase }
        _draft = State(initialValue: draft)
        _callsYou = State(initialValue: original.callsYou.joined(separator: ", "))
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $draft.name).onChange(of: draft.name) { old, new in
                        if isNew, [old, original.name].contains(where: { draft.wakePhrase == "Hey \($0)" }) || draft.wakePhrase == original.wakePhrase {
                            draft.wakePhrase = "Hey \(new)"
                        }
                    }
                    TextField(text: $callsYou, prompt: Text("Nothing in particular")) { rowTitle(.callsYou(original)) }
                    LabeledContent("Voice") {
                        HStack {
                            Picker("Voice", selection: $draft.voice) {
                                ForEach(Self.voices, id: \.about) { group in
                                    Section(group.about) { ForEach(group.voices) { Text(Self.name(of: $0)).tag($0.id) } }
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                            Button("Play", action: play).disabled(isPlaying || !model.isReady)
                        }
                    }
                    LabeledContent("Colour") { swatches }
                }
                Section {
                    TextField("Wake phrase", text: $draft.wakePhrase)
                    if isPhraseNew { trial }
                }
                Section {
                    text("Personality", $draft.personality, lines: 8)
                    text("How it speaks", $draft.speakingRules, lines: 5)
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(count.formatted()) of \(Profile.maxPersonalityCharacters.formatted()) characters").monospacedDigit()
                            .font(.callout).foregroundStyle(count > Profile.maxPersonalityCharacters ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                        Note("A character changes style only. It can’t change what needs your approval, permissions, the AI or shortcuts.")
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            footer.padding(16)
        }
        .frame(width: 560, height: 640)
        .onChange(of: draft.wakePhrase) { if model.trial != nil { model.tryPhrase(nil) } }
        .onDisappear { if model.trial != nil { model.tryPhrase(nil) } }
    }

    private var footer: some View {
        HStack {
            if model.store.isBuiltIn(original.id) {
                Button("Reset to original…") { isResetting = true }
                    .disabled(!model.store.isEdited(original.id))
                    .confirmationDialog("Reset \(original.name) to the original?", isPresented: $isResetting) {
                        Button("Reset", role: .destructive) { finish { try model.delete(original.id) } }
                    } message: { Text("Your changes to \(original.name) are lost, including what \(original.name) calls you.") }
            } else if !isNew {
                Button("Delete…", role: .destructive) { isDeleting = true }
                    .confirmationDialog("Delete \(original.name)?", isPresented: $isDeleting) {
                        Button("Delete", role: .destructive) { finish { try model.delete(original.id) } }
                    } message: { Text("Export it first if you want to keep it.") }
            }
            if let problem = problem ?? invalid {
                Text(problem).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Save") { finish { try model.save(finished) } }
                .keyboardShortcut(.defaultAction)
                .disabled(invalid != nil || isPhraseNew && !isPhraseHeard && model.canHear)
        }
    }

    private var count: Int { draft.personality.count + draft.speakingRules.count }
    private var isPhraseNew: Bool { draft.wakePhrase != original.wakePhrase }
    private var isPhraseHeard: Bool { model.trial?.phrase == draft.wakePhrase && model.trial?.isDone == true }

    private var finished: Profile {
        var new = original
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        if name != original.name { new.rename(to: name) }
        new.callsYou = Self.names(in: callsYou)
        (new.voice, new.accentColor) = (draft.voice, draft.accentColor)
        (new.personality, new.speakingRules) = (draft.personality, draft.speakingRules)
        if isPhraseNew {
            new.wakePhrase = draft.wakePhrase.trimmingCharacters(in: .whitespaces)
            new.wakeVariants = isPhraseHeard ? model.trial?.spellings ?? [] : []
        }
        return new
    }

    private var invalid: String? {
        do { try finished.validate() } catch { return Self.describe(error) }
        return nil
    }

    private func finish(_ what: () throws -> Void) {
        do {
            try what()
            dismiss()
        } catch { problem = Self.describe(error) }
    }

    static func describe(_ error: any Error) -> String {
        switch error {
        case ProfileError.fileTooLarge, ProfileError.unreadable: "This isn’t a character’s file."
        case ProfileError.unsupportedSchema: "This character is for a newer version of the app."
        case ProfileError.invalid("name"): "Choose a name that isn’t an everyday word."
        case ProfileError.invalid("wakePhrase"): "Choose a wake phrase of up to five words, with a name in it."
        case ProfileError.invalid("callsYou"): "Up to ten names for you, of up to 40 characters."
        case ProfileError.invalid("personality"): "The personality is too long."
        case ProfileError.invalid: "Something in this character can’t be used."
        default: "The character couldn’t be saved."
        }
    }

    private static let voices = Dictionary(grouping: SpokenVoice.all, by: \.about).sorted { $0.key < $1.key }.map { (about: $0.key, voices: $0.value) }

    private func play() {
        isPlaying = true
        Task {
            problem = await model.tryVoice(draft.voice, as: draft.name).map { "This voice couldn’t play: \($0.description)" }
            isPlaying = false
        }
    }

    nonisolated static func names(in text: String) -> [String] { text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    nonisolated static func name(of voice: SpokenVoice) -> String { "\(voice.name), \(voice.isBritish ? "British" : "American")" }

    nonisolated static let colours = [("Coral", "#FF7F6B"), ("Blue", "#7CC7F2"), ("Green", "#1F6F54"), ("Gold", "#B98A1D"), ("Purple", "#8A5FA8")]

    private var swatches: some View {
        let own = Self.colours.contains { $0.1 == original.accentColor } ? [] : [("Its own", original.accentColor)]
        return HStack(spacing: 8) {
            ForEach(Self.colours + own, id: \.1) { name, hex in
                let isChosen = hex == draft.accentColor
                Button { draft.accentColor = hex } label: {
                    Circle().fill(Color(profile: hex)).frame(width: 20, height: 20)
                        .overlay { if isChosen { Circle().strokeBorder(.primary, lineWidth: 2).padding(-4) } }
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
    }

    private func text(_ name: String, _ text: Binding<String>, lines: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name)
            TextEditor(text: text).font(.body).scrollContentBackground(.hidden).frame(height: lines * 17).accessibilityLabel(name)
                .padding(6).background(.background, in: .rect(cornerRadius: 6)).overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.separator) }
        }
    }

    @ViewBuilder private var trial: some View {
        let trial = model.trial?.phrase == draft.wakePhrase ? model.trial : nil
        LabeledContent {
            if let trial {
                HStack(spacing: 6) {
                    ForEach(0..<WakeTrial.times, id: \.self) { number in
                        Image(systemName: number < trial.heard ? "checkmark.circle.fill" : "\(number + 1).circle").font(.title2)
                            .foregroundStyle(number < trial.heard ? AnyShapeStyle(Color(profile: draft.accentColor)) : AnyShapeStyle(.secondary))
                    }
                }
                .accessibilityHidden(true)
            } else {
                Button("Start") { model.tryPhrase(draft.wakePhrase) }.disabled(!model.isReady || invalid != nil || !model.canHear)
            }
        } label: {
            Text("Say it three times")
            Text(advice(trial))
        }
    }

    private func advice(_ trial: WakeTrial?) -> String {
        guard let trial else {
            if let missing = model.missing { return "Allow \(missing.rawValue) to try it, or save it untried" }
            if !model.canHear { return "Without a microphone it is saved untried" }
            return model.isReady ? "So you know it’s heard, before it is saved" : "Once the app is ready, you can try it here"
        }
        if trial.isDone { return "Heard three times" }
        if !model.isMicrophoneOn { return model.isMuted ? "The microphone is off. Unmute it in the menu bar" : "Waiting for the microphone" }
        if let missed = trial.missed { return "I heard “\(missed.prefix(40))”. Say it again" }
        return ["Say “\(trial.phrase)” now", "Heard once. Twice more", "Heard twice. Once more"][min(trial.heard, 2)]
    }
}
