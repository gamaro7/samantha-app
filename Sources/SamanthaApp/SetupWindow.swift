import AppKit
import SamanthaBrain
import SamanthaCore
import SamanthaSpeech
import SwiftUI

@MainActor
final class SetupWindow {
    @MainActor @Observable final class Place {
        var step = 0 { didSet { moved(step) } }
        @ObservationIgnored var moved: (Int) -> Void = { _ in }
        @ObservationIgnored var begin: () -> Void = {}
        @ObservationIgnored var finish: () -> Void = {}
        @ObservationIgnored var bringForward: () -> Void = {}
    }

    static var isDone: Bool { UserDefaults.standard.bool(forKey: "isSetUp") }

    private let model: AppModel
    private let place = Place()
    private let window: AppWindow

    init(_ model: AppModel) {
        self.model = model
        window = AppWindow(Samantha.setupWindow) { [place] in SetupView(model: model, place: place) }
        window.closed = { [weak self] in self?.closed() }
        place.begin = { model.isSettingUp = true; model.start() }
        place.finish = { [weak self] in self?.window.close() }
        place.bringForward = { [weak self] in self?.show() }
    }

    func show() {
        if !window.isMade {
            place.step = min(UserDefaults.standard.integer(forKey: "setupStep"), 5)
            place.moved = { UserDefaults.standard.set($0, forKey: "setupStep") }
            if place.step > 0 { place.begin() }
        }
        window.show()
    }

    private func closed() {
        guard place.step > 0 else { return NSApp.terminate(nil) }
        model.isSettingUp = false
        if place.step > 1 { UserDefaults.standard.set(true, forKey: "isSetUp") }
        model.greet()
    }
}

struct SetupView: View {
    let model: AppModel
    @Bindable var place: SetupWindow.Place
    @State private var name = ""
    @State private var problem: String?
    @State private var start: (at: Date, done: Int)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(["Who would you like to talk to?", "Three permissions", model.isReady ? "My ears and voice are ready" : "Downloading my ears and voice", "Connect an AI", "Talk to me from another device", "How to talk to me"][place.step])
                .font(.title2.weight(.semibold)).padding([.horizontal, .top], 24).accessibilityAddTraits(.isHeader)
            Group {
                switch place.step {
                case 0: who
                case 1: permissions
                case 2: downloads
                case 3: connect
                case 4: phone
                default: HowItWorks(model: model)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer.padding(16)
        }
        .frame(width: 540, height: [470, 560, 590, 620, 600, 720][place.step])
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0..<6) { Circle().fill($0 == place.step ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary)).frame(width: 7, height: 7) }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(place.step + 1) of 6")
            Spacer()
            switch place.step {
            case 0: Button("Continue", action: begin).keyboardShortcut(.defaultAction)
            case 1: Button("Continue") { place.step = 2 }.keyboardShortcut(.defaultAction).disabled(model.missing != nil)
            case 2: Button(model.isReady ? "Continue" : "Continue in background") { place.step = 3 }.keyboardShortcut(.defaultAction)
            case 3:
                if let provider = model.ai.connection?.provider, model.ai.connected.contains(provider) {
                    Button("Continue") { place.step = 4 }.keyboardShortcut(.defaultAction)
                } else {
                    Button("Skip for now") { place.step = 4 }
                }
            case 4:
                if model.preferences.values.isRemoteOn {
                    Button("Continue") { place.step = 5 }.keyboardShortcut(.defaultAction)
                } else {
                    Button("Skip for now") { place.step = 5 }
                    Button("Set up Remote") { Task { await model.remote.turnOn() } }.keyboardShortcut(.defaultAction)
                        .disabled(RemoteService.unavailable != nil || model.remote.pairing != .idle)
                }
            default: Button("Start", action: place.finish).keyboardShortcut(.defaultAction)
            }
        }
    }

    private static let characters = ["samantha": "Warm, playful", "jarvis": "Dry British wit", "alfred": "Refined, sardonic"]

    private var who: some View {
        let active = model.status.profile
        return VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                ForEach(model.profiles) { profile in
                    let isChosen = profile.id == active.id, accent = Color(profile: profile.accentColor)
                    Button { model.use(profile.id) } label: {
                        VStack(spacing: 6) {
                            HerLine(form: .speaking, accent: accent).environment(\.holdsStill, true)
                            Text(profile.name).fontWeight(.semibold)
                            Text(Self.characters[profile.id] ?? "Your own").font(.callout).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.background.secondary, in: .rect(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isChosen ? AnyShapeStyle(accent) : AnyShapeStyle(.separator), lineWidth: isChosen ? 2 : 1) }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("What should I call you?")
                TextField("What should I call you?", text: $name, prompt: Text("Your name")).textFieldStyle(.roundedBorder).labelsHidden()
            }
            if let problem { Text(problem).foregroundStyle(.red) }
            Note("Every character calls you by this name. You can change it later in Settings, or make a character of your own.")
        }
        .padding(24)
    }

    private func begin() {
        let name = name.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty {
            for var profile in model.profiles where profile.callsYou != [name] {
                profile.callsYou = [name]
                do { try model.save(profile) } catch { return problem = ProfileEditor.describe(error) }
            }
        }
        (problem, place.step) = (nil, 1)
        place.begin()
    }

    private var permissions: some View { PermissionList(model: model, bringForward: place.bringForward) }

    private var downloads: some View {
        let download = model.download, hearing = download?.hearing ?? 0, done = download?.done ?? 0
        return VStack(spacing: 0) {
            Readying(isReady: model.isReady).padding([.horizontal, .top], 20)
            downloadBars(download, hearing: hearing, done: done)
        }
        .onChange(of: download?.done, initial: true) { if start == nil, let download { start = (.now, download.done) } }
    }

    private func downloadBars(_ download: ModelStore.Progress?, hearing: Int, done: Int) -> some View {
        Form {
            Section {
                bar("Listening", done: min(done, hearing), of: hearing)
                bar("Voice", done: max(0, done - hearing), of: (download?.total ?? 0) - hearing)
                if let problem = model.problem, problem.stopsHer {
                    TryAgain(problem, model)
                } else if !model.isReady, download == nil {
                    LabeledContent("Getting ready. The first time takes a few minutes") { ProgressView().controlSize(.small) }
                }
            } footer: {
                Note("This happens once. Afterwards I hear and speak without the internet, and your voice goes nowhere but this Mac.")
            }
        }
        .formStyle(.grouped)
    }

    private func bar(_ name: String, done: Int, of total: Int) -> some View {
        let isDone = model.download == nil && model.problem?.stopsHer != true || total > 0 && done >= total
        return VStack(alignment: .leading, spacing: 6) {
            LabeledContent(name) { Text(isDone ? "Done" : total == 0 ? "" : "\(done / 1_000_000) of \(total / 1_000_000) MB\(done > 0 ? left : "")").monospacedDigit() }
            ProgressView(value: isDone ? 1 : Double(done) / Double(max(total, 1))).accessibilityLabel(name)
        }
    }

    private var left: String {
        guard let start, let download = model.download else { return "" }
        let seconds = Date.now.timeIntervalSince(start.at), done = Double(download.done - start.done)
        guard seconds > 3, done > 0 else { return "" }
        let minutes = Int((Double(download.total - download.done) / done * seconds / 60).rounded(.up))
        return minutes <= 1 ? ", less than a minute left" : ", about \(minutes) minutes left"
    }

    private var phone: some View {
        let remote = model.remote
        return VStack(alignment: .leading, spacing: 0) {
            Note("Remote lets you write or talk to \(model.status.profile.name) from another device’s browser, also when you’re away from this Mac. It stays off until you set it up.")
                .padding([.horizontal, .top], 24)
            Form {
                Section {
                    LabeledContent { EmptyView() } label: {
                        Text("Your device")
                        Text("Its browser, with nothing to install")
                    }
                    LabeledContent { EmptyView() } label: {
                        Text("Signing in")
                        Text("Face ID, a fingerprint or your device’s passcode")
                    }
                    LabeledContent { EmptyView() } label: {
                        Text("Your Mac’s password")
                        Text("Asked once, so you can unlock this Mac from another device. It stays on this Mac")
                    }
                } footer: {
                    if let unavailable = RemoteService.unavailable { Note(unavailable) }
                }
                PairingCard(remote: remote)
                if model.preferences.values.isRemoteOn, remote.pairing == .idle {
                    Section { Text(remote.problem ?? (remote.devices.isEmpty ? "Remote is on. Pair a device any time in Settings, Remote." : "Remote is on, with \(remote.devices.map(\.name).formatted()).")) }
                }
            }
            .formStyle(.grouped)
        }
    }

    private var connect: some View {
        let ai = model.ai
        return Form {
            Section {
                ForEach(Connection.Provider.allCases, id: \.self) { ProviderRow(provider: $0, ai: ai) }
            } footer: { Note("Keys stay on this Mac, with Samantha’s settings. Without an AI, instant commands such as “scroll down” still work.") }
            Section { SentList(to: (ai.draft ?? ai.connection)?.receiver ?? "the AI you choose").padding(.vertical, 4) }
        }
        .formStyle(.grouped)
        .task { ai.refresh() }
    }
}

private struct Readying: View {
    let isReady: Bool
    private static let look = Ribbon.Look(thin: 1.04, thick: 3.46, glow: 160.0 / 185)

    var body: some View {
        ZStack {
            Her.film
            HerRibbon(look: Self.look, ink: Her.cream)
                .environment(\.holdsStill, isReady)
                .frame(width: 160 + 2 * Ribbon.reach(Self.look), height: 72)
        }
        .frame(height: 124)
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(isReady ? "Ready" : "Getting ready")
    }
}
