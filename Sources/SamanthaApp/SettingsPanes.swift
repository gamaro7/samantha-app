import AppKit
import SamanthaControl
import SamanthaCore
import SamanthaRemote
import SamanthaSpeech
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct GeneralPane: View {
    let model: AppModel
    @Bindable var preferences: Preferences
    private var profile: Profile { model.status.profile }
    private var she: String { profile.pronouns.subject }

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.shortcut) {
                    ForEach(Shortcut.Keys.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: {
                    let isTaken = model.problem == .shortcutTaken
                    rowTitle(.shortcut(preferences.values.shortcut, isTaken: isTaken), isProblem: isTaken)
                }
                LoginToggle(login: model.login)
                Toggle(isOn: $preferences.values.keepsMacAwake) { rowTitle(.keepAwake(preferences.values.keepsMacAwake, she)) }
                Toggle(isOn: $preferences.values.hasChimes) { rowTitle(.chimes(preferences.values.hasChimes, she)) }
            }
            Section {
                HStack(spacing: 12) {
                    FacePreview(profile: profile)
                    Toggle(isOn: $preferences.values.hasFace) { rowTitle(.faceToFace(preferences.values.hasFace, profile)) }
                }
                timePicker($preferences.values.faceAfter, .comesUpAfter(preferences.values))
                    .disabled(!preferences.values.hasFace)
                Toggle(isOn: $preferences.values.showsWork) { rowTitle(.showTheWork(preferences.values, profile)) }
                    .disabled(!preferences.values.hasFace)
            }
            Section("Pill") {
                ScreenPreview(profile: profile, layout: preferences.values).listRowInsets(.init(top: 7, leading: 7, bottom: 7, trailing: 7))
                Toggle(isOn: $preferences.values.isMenuBarOnly) { rowTitle(.menuBarOnly(preferences.values.isMenuBarOnly)) }
                Picker(selection: $preferences.values.pillPlace) {
                    ForEach(PillPlace.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: { rowTitle(.position(preferences.values, she)) }
                .disabled(preferences.values.isMenuBarOnly)
                Picker(PhoneSetting.size(preferences.values).label, selection: $preferences.values.pillSize) {
                    ForEach(PillSize.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .disabled(preferences.values.isMenuBarOnly)
            }
            Section {
                VersionRow(updates: model.updates, name: profile.name)
            }
        }
        .formStyle(.grouped)
    }
}

struct VersionRow: View {
    let updates: Updates
    let name: String

    var body: some View {
        let state = updates.state, row = state.row(name, checked: updates.checked)
        LabeledContent {
            HStack(spacing: 8) {
                if case .checking = state { ProgressView().controlSize(.small) }
                ForEach(row.acts, id: \.self) { act in Button(act.rawValue) { updates.press(act) } }.disabled(state == .looking)
            }
        } label: {
            Text("Version \(Updates.current)")
            if row.isProblem { Text(row.words).foregroundStyle(.red) } else { Text(row.words) }
            if case .downloading = state { ProgressView(value: state.fraction).accessibilityLabel("Downloaded") }
        }
    }
}

@MainActor @Observable
final class OpenAtLogin {
    private var status = SMAppService.Status.notRegistered
    @ObservationIgnored private var changes = 0

    var isOn: Bool { status == .enabled }
    var waitsForYou: Bool { status == .requiresApproval }

    func look() async {
        let before = changes, now = await Self.now()
        if before == changes { status = now }
    }

    func set(_ on: Bool) async -> String? {
        changes += 1
        let isTaken = await Self.change(to: on)
        status = await Self.now()
        guard isTaken else { return "macOS didn’t allow this. Look under Login Items in System Settings." }
        return on && waitsForYou ? "Allow Samantha under Login Items in System Settings." : nil
    }

    @concurrent private static func now() async -> SMAppService.Status { SMAppService.mainApp.status }

    @concurrent private static func change(to on: Bool) async -> Bool {
        do { if on { try SMAppService.mainApp.register() } else { try await SMAppService.mainApp.unregister() } } catch { return false }
        return true
    }
}

struct LoginToggle: View {
    let login: OpenAtLogin
    @State private var problem: String?

    var body: some View {
        Toggle(isOn: Binding { login.isOn } set: { on in Task { await set(on) } }) {
            rowTitle(.openAtLogin(login.isOn, problem: problem), isProblem: problem != nil)
        }
        .task { await login.look() }
    }

    private func set(_ on: Bool) async {
        problem = await login.set(on)
        if on, login.waitsForYou { SMAppService.openSystemSettingsLoginItems() }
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
                Toggle(isOn: $preferences.values.wakesByName) { rowTitle(.wakePhrase(preferences.values.wakesByName, model.status.profile.wakePhrase)) }
                timePicker($preferences.values.minutesAwake, .stayAwake(preferences.values.minutesAwake, goodbye: model.status.profile.goodbye))
                Toggle(isOn: $preferences.values.mayBeInterrupted) { rowTitle(.interrupt(preferences.values.mayBeInterrupted, model.status.profile)) }
            }
            Section {
                ForEach(SoundUse.allCases, id: \.self) { soundPicker($0) }
                LabeledContent {
                    Button("Sound Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!) }
                } label: { Text("The Mac’s own are chosen in macOS").foregroundStyle(.secondary) }
            }
            speechFiles
        }
        .formStyle(.grouped)
    }

    private func soundPicker(_ use: SoundUse) -> some View {
        let choices = PhoneSetting.soundChoices(use, preferences.values, model.soundDevices)
        return Picker(selection: Binding { preferences.values[use]?.device.uid } set: { uid in model.choose(choices.first { $0.0?.uid == uid }?.0, as: use) }) {
            ForEach(choices.prefix(1), id: \.0) { Text($0.1).tag($0.0?.uid) }
            Divider()
            ForEach(choices.dropFirst(), id: \.0) { Text($0.1).tag($0.0?.uid) }
        } label: { rowTitle(.sound(use, preferences.values, model.soundDevices, she), isProblem: model.absent(use) != nil) }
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
            Note("Both run on this Mac. They download once, then work without the internet, and your voice goes nowhere but this Mac.")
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

    private var apps: [String] { Self.apps(preferences.values) }
    private var she: String { pronouns.subject }

    @concurrent static func apps(now values: Preferences.Values) async -> [String] { apps(values) }

    private nonisolated static func apps(_ values: Preferences.Values) -> [String] {
        let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }
            .compactMap { $0.bundleURL?.deletingPathExtension().lastPathComponent }
        return Set(open + [values.rules.onlyApp, values.writesIn].compactMap { $0 }).sorted()
    }

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.rules.asksEveryTime) {
                    ForEach(PhoneSetting.asking, id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(.askBefore(preferences.values.rules.asksEveryTime)) }
                Picker(selection: $preferences.values.rules.onlyApp) {
                    Text(PhoneSetting.anyApp).tag(String?.none)
                    ForEach(apps, id: \.self) { Text($0).tag(String?.some($0)) }
                } label: { rowTitle(.workIn(preferences.values.rules.onlyApp, apps: apps, she)) }
                Picker(selection: $preferences.values.rules.isSlow) {
                    ForEach(PhoneSetting.paces, id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(.pace(preferences.values.rules.isSlow, she)) }
                Picker(selection: $preferences.values.writesIn) {
                    Text(PhoneSetting.namedApp).tag(String?.none)
                    ForEach(apps, id: \.self) { Text($0).tag(String?.some($0)) }
                } label: { rowTitle(.writeIn(preferences.values.writesIn, apps: apps)) }
                Toggle(isOn: $preferences.values.rules.goesBack) { rowTitle(.returnToApp(preferences.values.rules.goesBack, she)) }
                Toggle(isOn: $preferences.values.rules.mayRunCommands) { rowTitle(.terminal(preferences.values.rules.mayRunCommands, she)) }
            }
            Section(PhoneSetting.neverSeen([], she).label) {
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

    static func name(_ bundle: String) -> String {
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
                    ForEach(PhoneSetting.histories.dropLast(), id: \.0) { Text($0.1).tag($0.0) }
                    Divider()
                    ForEach(PhoneSetting.histories.suffix(1), id: \.0) { Text($0.1).tag($0.0) }
                } label: { rowTitle(.keepHistory(preferences.values.historyDays, model.status.profile.name)) }
                LabeledContent {
                    Button("Show History…") { model.openHistory(.conversations) }
                } label: {
                    Text("Search past days, or clear them").foregroundStyle(.secondary)
                }
            }
            Section("Memory") {
                Toggle(isOn: $preferences.values.remembers) { rowTitle(.remembers(preferences.values.remembers, model.status.profile.name)) }
                LabeledContent {
                    Button("Show Memories…") { model.openHistory(.memories) }
                } label: {
                    Text("Read the notes, or forget them").foregroundStyle(.secondary)
                }
            }
            Section {
                SentList(to: model.ai.connection?.receiver ?? "the AI you choose").padding(.vertical, 4)
            } header: {
                Text("What is sent")
            } footer: {
                Note("With Remote on, the conversation, \(model.status.profile.name)’s voice, pictures of the screen and these settings also go to the device you connect, encrypted.")
            }
            Section {
                LabeledContent {
                    Button("Delete…", role: .destructive) { isDeleting = true }
                } label: { rowTitle(.deleteMyData(problem: problem)) }
            }
        }
        .formStyle(.grouped)
        .alert("Delete everything Samantha keeps on this Mac?", isPresented: $isDeleting) {
            Button("Delete and quit", role: .destructive) {
                Task { do { try await model.deleteEverything() } catch { problem = "Something couldn’t be deleted. Try again." } }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Models, keys, settings, history, memories, what was learned, the characters you made, paired devices and the Mac’s password. This can’t be undone. Export a character first if you want to keep it.")
        }
    }
}

struct SentList: View {
    let company: String
    init(to company: String) { self.company = company }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            list("Sent to \(company)", [
                "What is heard while awake, as text, with the date and time, and when you last talked", "The character in use, and what it calls you", "Its settings, whether Face to Face is up, and the device you use", "The name of the app and window in front", "A picture of the screen, in a task or when you ask about it", "The control with the cursor, the ones looked up by name, and the items of a list or menu",
                "The text of a page or box, when a task needs it read", "The answer of an AI tool, after a message was sent to it", "What a terminal command prints, if you turned those on", "The goal of a task in progress, and what is left",
                "Each conversation as it ends, and notes from past ones, when memory is on", "The part of your history looked up, when you ask about earlier", "What was learned that fits your request",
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
