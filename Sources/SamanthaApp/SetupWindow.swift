import AppKit
import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSpeech
import SwiftUI

@MainActor
final class SetupWindow: NSObject, NSWindowDelegate {
    @MainActor @Observable final class Place {
        var step = 0 { didSet { moved(step) } }
        @ObservationIgnored var moved: (Int) -> Void = { _ in }
        var news: String?
        @ObservationIgnored var begin: () -> Void = {}
        @ObservationIgnored var finish: () -> Void = {}
    }

    static var isDone: Bool { UserDefaults.standard.bool(forKey: "isSetUp") }

    private let model: AppModel
    private let place = Place()
    private var window: NSWindow?

    init(_ model: AppModel) {
        self.model = model
        super.init()
        place.begin = { model.isSettingUp = true; model.start() }
        place.finish = { [weak self] in self?.window?.close() }
    }

    func show() {
        if window == nil {
            place.news = model.bringOverOldSettings()
            place.step = min(UserDefaults.standard.integer(forKey: "setupStep"), 3)
            place.moved = { UserDefaults.standard.set($0, forKey: "setupStep") }
            if place.step > 0 { place.begin() }
            let new = NSWindow(contentViewController: NSHostingController(rootView: SetupView(model: model, place: place)))
            (new.title, new.styleMask, new.isReleasedWhenClosed) = ("Set up Samantha", [.titled, .closable, .miniaturizable], false)
            new.delegate = self
            new.center()
            window = new
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        guard place.step > 0 else { return NSApp.terminate(nil) }
        model.isSettingUp = false
        UserDefaults.standard.set(true, forKey: "isSetUp")
    }
}

struct SetupView: View {
    let model: AppModel
    @Bindable var place: SetupWindow.Place
    @State private var name = ""
    @State private var problem: String?
    @State private var start: (at: Date, done: Int)?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(["Who would you like to talk to?", "Three permissions", model.isReady ? "My ears and voice are ready" : "Downloading my ears and voice", "Connect an AI"][place.step])
                .font(.title2.weight(.semibold)).padding([.horizontal, .top], 24).accessibilityAddTraits(.isHeader)
            Group {
                switch place.step {
                case 0: who
                case 1: permissions
                case 2: downloads
                default: connect
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            footer.padding(16)
        }
        .frame(width: 540, height: [470, 470, 590, 620][place.step])
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 6) {
                ForEach(0..<4) { Circle().fill($0 == place.step ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary)).frame(width: 7, height: 7) }
            }
            .accessibilityElement()
            .accessibilityLabel("Step \(place.step + 1) of 4")
            Spacer()
            switch place.step {
            case 0: Button("Continue", action: begin).keyboardShortcut(.defaultAction)
            case 1: Button("Continue") { place.step = 2 }.keyboardShortcut(.defaultAction)
            case 2: Button(model.isReady ? "Continue" : "Continue in background") { place.step = 3 }.keyboardShortcut(.defaultAction)
            default:
                if let provider = model.ai.connection?.provider, model.ai.connected.contains(provider) {
                    Button("Done", action: place.finish).keyboardShortcut(.defaultAction)
                } else {
                    Button("Skip for now", action: place.finish)
                }
            }
        }
    }

    private static let characters = ["samantha": "Warm, playful", "jarvis": "Dry British wit", "alfred": "Refined, sardonic"]

    private var who: some View {
        let active = model.status.profile
        return VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                ForEach(model.profiles) { profile in
                    let isChosen = profile.id == active.id
                    Button { model.use(profile.id) } label: {
                        VStack(spacing: 6) {
                            HerLine.path(.speaking, at: 0.4, level: 0.7).stroke(style: .init(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                                .foregroundStyle(Color(profile: profile.accentColor, scheme)).frame(width: 68, height: 30)
                            Text(profile.name).fontWeight(.semibold)
                            Text(Self.characters[profile.id] ?? "Your own").font(.callout).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 16)
                        .background(.background.secondary, in: .rect(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(isChosen ? AnyShapeStyle(Color(profile: profile.accentColor, scheme)) : AnyShapeStyle(.separator), lineWidth: isChosen ? 2 : 1) }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("What should I call you?")
                TextField("What should I call you?", text: $name, prompt: Text(active.callsYou.first ?? "Your name")).textFieldStyle(.roundedBorder).labelsHidden()
            }
            if let problem { Text(problem).foregroundStyle(.red) }
            Note("You can change this later, or make a profile of your own.")
            if let news = place.news { Note(news) }
        }
        .padding(24)
    }

    private func begin() {
        let name = name.trimmingCharacters(in: .whitespaces)
        var profile = model.status.profile
        if !name.isEmpty, profile.callsYou != [name] {
            profile.callsYou = [name]
            do { try model.save(profile) } catch { return problem = ProfileEditor.describe(error) }
        }
        (problem, place.step) = (nil, 1)
        place.begin()
    }

    private var permissions: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            Form {
                Section {
                    permission("Microphone", "To hear you. Without it, you can still type.", AudioEngine.isMicrophoneAllowed) {
                        Task { if await !AudioEngine.askForMicrophone() { open("Privacy_Microphone") } }
                    }
                    permission("Accessibility", "To press buttons and type for you. Without it, I can talk but not act.", Computer.isAllowed) { Computer.askForPermission() }
                    permission("Screen Recording", "To see apps that don’t describe their buttons. macOS may ask to reopen the app.", ScreenCapture.isAllowed) {
                        ScreenCapture.askForPermission()
                    }
                } footer: { Note("macOS asks you to confirm each one. You can turn them off in System Settings at any time.") }
            }
            .formStyle(.grouped)
        }
    }

    private func permission(_ name: String, _ why: String, _ isAllowed: Bool, _ ask: @escaping () -> Void) -> some View {
        LabeledContent {
            if isAllowed { Text("\(Image(systemName: "checkmark")) Allowed").foregroundStyle(.green) } else { Button("Allow", action: ask).accessibilityLabel("Allow \(name)") }
        } label: {
            Text(name)
            Text(why)
        }
    }

    private func open(_ page: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)")!)
    }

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
                    LabeledContent {
                        Button("Try again") { model.press(.retry) }
                    } label: { Text(problem.pill.text.text).foregroundStyle(.red) }
                } else if !model.isReady, download == nil {
                    LabeledContent("Getting ready. The first time takes a few minutes") { ProgressView().controlSize(.small) }
                }
            } footer: {
                Note("This happens once. Afterwards I hear and speak without the internet, and your voice never leaves this Mac.")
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

    private var connect: some View {
        let ai = model.ai
        return Form {
            Section {
                ForEach(Connection.Provider.allCases, id: \.self) { ProviderRow(provider: $0, ai: ai) }
            } footer: { Note("Keys are kept in your Keychain. Without an AI, instant commands such as “scroll down” still work.") }
            Section { SentList(to: (ai.draft ?? ai.connection)?.provider.company ?? "the AI you choose").padding(.vertical, 4) }
        }
        .formStyle(.grouped)
        .task { await ai.refresh() }
    }
}

private struct Readying: View {
    let isReady: Bool

    var body: some View {
        ZStack {
            Canvas { context, size in
                let area = CGRect(origin: .zero, size: size)
                Her.ground(context, Path(area), area)
            }
            TurningLoop(isTurning: !isReady, width: 5, gap: 3, period: 7, colors: (Her.line, Her.fadedLine))
                .frame(width: 160, height: 72)
        }
        .frame(height: 124)
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
        .accessibilityElement()
        .accessibilityLabel(isReady ? "Ready" : "Getting ready")
    }
}
