import AppKit
import SamanthaControl
import SamanthaCore
import SamanthaSpeech
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct GeneralPane: View {
    let model: AppModel
    @Bindable var preferences: Preferences

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.shortcut) {
                    ForEach(Shortcut.Keys.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: {
                    Text("Shortcut")
                    Text(model.problem == .shortcutTaken ? "macOS or another app uses these keys. Choose others." : "Tap to talk, hold to push to talk, tap twice to type")
                        .foregroundStyle(model.problem == .shortcutTaken ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
                LoginToggle()
                Toggle(isOn: $preferences.values.hasChimes) {
                    Text("Chimes")
                    Text("When \(model.status.profile.pronouns.subject) wakes, sleeps, asks or is stopped")
                }
            }
            Section("Pill") {
                ScreenPreview(profile: model.status.profile, layout: preferences.values).listRowInsets(.init(top: 7, leading: 7, bottom: 7, trailing: 7))
                Toggle(isOn: $preferences.values.isMenuBarOnly) {
                    Text("Menu bar only")
                    Text("No pill. The icon moves, and a click shows the words")
                }
                Picker(selection: $preferences.values.pillPlace) {
                    ForEach(PillPlace.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: {
                    Text("Position")
                    Text("Where \(model.status.profile.pronouns.subject) shows on the screen you are using")
                }
                .disabled(preferences.values.isMenuBarOnly)
                Picker("Size", selection: $preferences.values.pillSize) {
                    ForEach(PillSize.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .disabled(preferences.values.isMenuBarOnly)
            }
            Section {
                LabeledContent {
                    if case .newer(_, let page) = model.updates.state {
                        Link("Download", destination: page)
                    } else if Updates.repository != nil {
                        Button("Check now") { model.updates.check() }.disabled(model.updates.state == .checking)
                    }
                } label: {
                    Text("Version \(Updates.current)")
                    Text(update)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var update: String {
        if Updates.repository == nil { return "This copy was built without a place to look for updates" }
        return switch model.updates.state {
        case .checking: "Checking…"
        case .newer(let version, _): "Version \(version) is available"
        case .failed: "GitHub couldn’t be reached"
        case .upToDate, .unknown: model.updates.checked.map { "Up to date. Checked \($0.formatted(.relative(presentation: .named)))" } ?? "Not checked yet"
        }
    }
}

struct LoginToggle: View {
    @State private var isOn = SMAppService.mainApp.status == .enabled
    @State private var problem: String?

    var body: some View {
        Toggle(isOn: Binding { isOn } set: { set($0) }) {
            Text("Open at login")
            Text(problem ?? "Starts again after you restart the Mac").foregroundStyle(problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.red))
        }
    }

    private func set(_ on: Bool) {
        let service = SMAppService.mainApp
        do {
            if on { try service.register() } else { try service.unregister() }
            problem = nil
        } catch {
            problem = "macOS didn’t allow this. Look under Login Items in System Settings."
        }
        if on, service.status == .requiresApproval {
            problem = "Allow Samantha under Login Items in System Settings."
            SMAppService.openSystemSettingsLoginItems()
        }
        isOn = service.status == .enabled
    }
}

struct VoicePane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    private var she: String { model.status.profile.pronouns.subject }
    private var her: String { model.status.profile.pronouns.object }

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $preferences.values.wakesByName) {
                    Text("Wake phrase")
                    Text(preferences.values.wakesByName ? "Listens for “\(model.status.profile.wakePhrase)” on this Mac only" : "The microphone is off until you use the shortcut")
                }
                Picker(selection: $preferences.values.minutesAwake) {
                    ForEach([1, 5, 30], id: \.self) { Text($0 == 1 ? "1 minute" : "\($0) minutes").tag($0) }
                } label: {
                    Text("Stay awake for")
                    Text("After you stop talking. Say “\(model.status.profile.goodbye)” to end sooner")
                }
                Toggle(isOn: $preferences.values.mayBeInterrupted) {
                    Text("Interrupt by talking")
                    Text(preferences.values.mayBeInterrupted ? "Talk over \(her) and \(she) goes quiet" : "Only “stop”, \(model.status.profile.name) and the shortcut end what \(she) says")
                }
            }
            Section {
                LabeledContent("Microphone", value: AudioEngine.microphoneName ?? "None")
                LabeledContent("Speaker", value: AudioEngine.speakerName ?? "None")
                LabeledContent {
                    Button("Sound Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!) }
                } label: { Text("Follows the devices macOS uses, also when they change").foregroundStyle(.secondary) }
            }
            speechFiles
        }
        .formStyle(.grouped)
    }

    private var speechFiles: some View {
        let download = model.download, hearing = download?.hearing ?? 0, done = download?.done ?? 0, total = download?.total ?? 0
        return Section {
            part("Listening", "Turns what you say into text", done: min(done, hearing), of: hearing)
            part("Voice", "Speaks the replies", done: max(0, done - hearing), of: total - hearing)
            if let problem = model.problem, problem.stopsHer { TryAgain(problem, model) }
        } header: {
            Text("Ears and voice")
        } footer: {
            Note("Both run on this Mac. They download once, then work without the internet, and your voice never leaves this Mac.")
        }
    }

    private func part(_ name: String, _ what: String, done: Int, of total: Int) -> some View {
        LabeledContent {
            if model.isReady {
                Text("\(Image(systemName: "checkmark")) Ready").foregroundStyle(.green)
            } else if model.download != nil, total > 0, done < total {
                HStack {
                    ProgressView(value: Double(done), total: Double(total)).frame(width: 110).accessibilityLabel(name)
                    Text("\(done / 1_000_000) of \(total / 1_000_000) MB").monospacedDigit().foregroundStyle(.secondary)
                }
            } else if model.problem?.stopsHer == true {
                Text("Not ready").foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("Getting ready").foregroundStyle(.secondary)
                }
            }
        } label: {
            Text(name)
            Text(what)
        }
    }
}

struct ControlPane: View {
    @Bindable var preferences: Preferences
    let pronouns: Pronouns
    @State private var isAdding = false

    private var apps: [String] {
        let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap { $0.bundleURL?.deletingPathExtension().lastPathComponent }
        return Set(open + [preferences.values.rules.onlyApp, preferences.values.writesIn].compactMap { $0 }).sorted()
    }

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.rules.asksEveryTime) {
                    Text("Risky actions").tag(false)
                    Text("Every action").tag(true)
                } label: {
                    Text("Ask before")
                    Text("Deleting, paying and passwords always ask, and need a click")
                }
                Picker(selection: $preferences.values.rules.onlyApp) {
                    Text("Any app").tag(String?.none)
                    ForEach(apps, id: \.self) { Text($0).tag(String?.some($0)) }
                } label: {
                    Text("Work in")
                    Text("With one app chosen, \(pronouns.subject) does nothing in the others")
                }
                Picker(selection: $preferences.values.rules.isSlow) {
                    Text("Normal").tag(false)
                    Text("Slow").tag(true)
                } label: {
                    Text("Pace")
                    Text("Slow shows each place for a moment before \(pronouns.subject) acts there")
                }
                Picker(selection: $preferences.values.writesIn) {
                    Text("The app you name").tag(String?.none)
                    ForEach(apps, id: \.self) { Text($0).tag(String?.some($0)) }
                } label: {
                    Text("Write messages in")
                    Text("With one app chosen, you don’t have to name it")
                }
                Toggle(isOn: $preferences.values.rules.goesBack) {
                    Text("Return to your app")
                    Text("After \(pronouns.subject) wrote in another one")
                }
                Toggle(isOn: $preferences.values.rules.mayRunCommands) {
                    Text("Terminal commands")
                    Text("\(pronouns.subject.capitalized) shows the command and always asks first")
                }
            }
            Section("Apps \(pronouns.subject) never looks at") {
                LabeledContent {
                    Text("Always").foregroundStyle(.secondary)
                } label: {
                    Text("Password managers")
                    Text(ScreenCapture.passwordManagerApps.map(\.name).formatted(.list(type: .and)))
                }
                ForEach(preferences.values.rules.neverSeen.sorted(), id: \.self) { bundle in
                    LabeledContent(Self.name(bundle)) { Button("Remove") { preferences.values.rules.neverSeen.remove(bundle) } }
                }
                Button("Add app…") { isAdding = true }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isAdding, allowedContentTypes: [.application]) { result in
            if let app = try? result.get(), let bundle = Bundle(url: app)?.bundleIdentifier { preferences.values.rules.neverSeen.insert(bundle) }
        }
        .fileDialogDefaultDirectory(URL(filePath: "/Applications"))
    }

    private static func name(_ bundle: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle)?.deletingPathExtension().lastPathComponent ?? bundle
    }
}

struct PrivacyPane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    @State private var isDeleting = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section("History") {
                Picker(selection: $preferences.values.historyDays) {
                    Text("A week").tag(7)
                    Text("A month").tag(30)
                    Text("A year").tag(365)
                    Divider()
                    Text("Off").tag(0)
                } label: {
                    Text("Keep history")
                    Text("Your conversations and actions, day by day, on this Mac only. \(model.status.profile.name) looks things up in it when you ask about earlier. Anything said about a password or code is left out, and card numbers are hidden. Older days are deleted")
                }
                LabeledContent {
                    Button("Show History…") { model.openHistory(.conversations) }
                } label: {
                    Text("Search past days, or clear them").foregroundStyle(.secondary)
                }
            }
            Section("Memory") {
                Toggle(isOn: $preferences.values.remembers) {
                    Text("Remember past conversations")
                    Text("When a conversation ends, \(model.status.profile.name) keeps a short note of it, to pick up where you left off")
                }
                LabeledContent {
                    Button("Show Memories…") { model.openHistory(.memories) }
                } label: {
                    Text("Read the notes, or forget them").foregroundStyle(.secondary)
                }
            }
            Section("What is sent") { SentList(to: model.ai.connection?.provider.company ?? "the AI you choose").padding(.vertical, 4) }
            Section {
                LabeledContent {
                    Button("Delete…", role: .destructive) { isDeleting = true }
                } label: {
                    Text("Delete my data")
                    Text(problem ?? "Removes models, keys, settings, history, memories, what was learned and your own profiles")
                }
            }
        }
        .formStyle(.grouped)
        .alert("Delete everything Samantha keeps on this Mac?", isPresented: $isDeleting) {
            Button("Delete and quit", role: .destructive) {
                Task { do { try await model.deleteEverything() } catch { problem = "Something couldn’t be deleted. Try again." } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Models, keys, settings, history, memories, what was learned and the profiles you made. This can’t be undone. Export a profile first if you want to keep it.")
        }
    }
}

struct SentList: View {
    let company: String
    init(to company: String) { self.company = company }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            list("Sent to \(company)", [
                "What you say, as text, with the date and time", "The character in use, and what it calls you", "The name of the app and window in front", "A picture of the screen, at each step of a task", "The control with the cursor, and the ones looked up by name",
                "The text of a page or box, when a task needs it read", "The answer of an AI tool, after a message was sent to it", "What a terminal command prints, if you turned those on", "The goal of a task in progress, and what is left",
                "Notes from past conversations, when memory is on", "The part of your history looked up, when you ask about earlier", "What was learned that fits your request",
            ])
            list("Never sent", ["Your voice", "Password fields", "Password managers, and apps you exclude"])
        }
    }

    private func list(_ title: String, _ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).fontWeight(.semibold)
            ForEach(lines, id: \.self) { Text($0).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
