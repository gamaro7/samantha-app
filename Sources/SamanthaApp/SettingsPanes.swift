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
    @State var leftovers: Leftovers?
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var problem: String?
    @State private var asksToRemove = false
    @State private var removal: String?

    var body: some View {
        Form {
            Section {
                Picker(selection: $preferences.values.shortcut) {
                    ForEach(Shortcut.Keys.allCases, id: \.self) { Text($0.name).tag($0) }
                } label: {
                    Text("Shortcut")
                    Text(model.problem == .shortcutTaken ? "Another app uses these keys. Choose others." : "Tap to talk, hold to push to talk, tap twice to type")
                        .foregroundStyle(model.problem == .shortcutTaken ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                }
                Toggle(isOn: Binding { opensAtLogin } set: { setOpensAtLogin($0) }) {
                    Text("Open at login")
                    if let problem { Text(problem) }
                }
                Toggle(isOn: $preferences.values.hasChimes) {
                    Text("Chimes")
                    Text("When she wakes, sleeps, asks or is stopped")
                }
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
            if let leftovers, !leftovers.isEmpty { earlierVersion(leftovers) }
        }
        .formStyle(.grouped)
        .task {
            if leftovers == nil { leftovers = await Task.detached { Leftovers.find() }.value }
        }
    }

    private func earlierVersion(_ found: Leftovers) -> some View {
        let names = found.parts.map(\.name).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ", ")
        return Section("Earlier version") {
            if !found.parts.isEmpty {
                LabeledContent {
                    Button("Move to Trash…") { asksToRemove = true }
                } label: {
                    Text("The Python version left \(ByteCountFormatter.string(fromByteCount: found.bytes, countStyle: .file)) on this Mac")
                    Text(names)
                }
            }
            ForEach(found.otherPrograms, id: \.step) { program in
                VStack(alignment: .leading, spacing: 6) {
                    Text(program.step)
                    if let command = program.command {
                        HStack {
                            Text(command).font(.body.monospaced()).textSelection(.enabled)
                            Spacer()
                            Button("Copy") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(command, forType: .string)
                            }
                            .accessibilityLabel("Copy \(command)")
                        }
                    }
                }
            }
            if let removal { Text(removal).foregroundStyle(.secondary) }
        }
        .confirmationDialog("Move the earlier version to the Trash?", isPresented: $asksToRemove) {
            Button("Move to Trash", role: .destructive) { remove(found) }
        } message: {
            Text("\(names). Your settings were already brought over, and its settings file stays where it is.")
        }
    }

    private func remove(_ found: Leftovers) {
        do {
            try found.moveToTrash()
            removal = "Moved to the Trash. Empty the Trash to free the space."
        } catch {
            removal = "Some of it couldn’t be moved to the Trash: \(error.localizedDescription)"
        }
        Task { leftovers = await Task.detached { Leftovers.find() }.value }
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

    private func setOpensAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            problem = nil
        } catch { problem = "macOS didn’t allow this. Look under Login Items in System Settings." }
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}

struct VoicePane: View {
    let model: AppModel
    @Bindable var preferences: Preferences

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
                    Text("After you stop talking. Then she needs her name again")
                }
                Toggle(isOn: $preferences.values.mayBeInterrupted) {
                    Text("Interrupt by talking")
                    Text(preferences.values.mayBeInterrupted ? "Talk over her and she goes quiet" : "Only “stop”, her name and the shortcut end what she says")
                }
            }
            Section {
                LabeledContent("Microphone", value: AudioEngine.microphoneName ?? "None")
                LabeledContent("Speaker", value: AudioEngine.speakerName ?? "None")
                LabeledContent {
                    Button("Sound Settings…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")!) }
                } label: { Text("Follows the devices macOS uses, also when they change").foregroundStyle(.secondary) }
            }
        }
        .formStyle(.grouped)
    }
}

struct ControlPane: View {
    @Bindable var preferences: Preferences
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
                    Text("With one app chosen, she does nothing in the others")
                }
                Picker(selection: $preferences.values.rules.isSlow) {
                    Text("Normal").tag(false)
                    Text("Slow").tag(true)
                } label: {
                    Text("Pace")
                    Text("Slow shows each place for a moment before she acts there")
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
                    Text("After she wrote in another one")
                }
                Toggle(isOn: $preferences.values.rules.mayRunCommands) {
                    Text("Terminal commands")
                    Text("She shows the command and always asks first")
                }
            }
            Section("Apps she never looks at") {
                LabeledContent("Password managers") { Text("Always").foregroundStyle(.secondary) }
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
            Section {
                Toggle(isOn: $preferences.values.keepsTranscripts) {
                    Text("Keep transcripts")
                    Text("What you ask and what she answers, in a text file for each day, on this Mac only")
                }
                if preferences.values.keepsTranscripts {
                    LabeledContent("Transcripts") {
                        Button("Show in Finder") {
                            try? FileManager.default.createDirectory(at: OwnData.transcripts, withIntermediateDirectories: true)
                            NSWorkspace.shared.open(OwnData.transcripts)
                        }
                    }
                }
            }
            Section("What is sent") { SentList(to: model.ai.connection?.provider.company ?? "the AI you choose").padding(.vertical, 4) }
            Section {
                LabeledContent {
                    Button("Delete…", role: .destructive) { isDeleting = true }
                } label: {
                    Text("Delete my data")
                    Text(problem ?? "Removes models, keys, settings, transcripts and your own profiles")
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
            Text("Models, keys, settings, transcripts and the profiles you made. This can’t be undone. Export a profile first if you want to keep it.")
        }
    }
}

struct SentList: View {
    let company: String
    init(to company: String) { self.company = company }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            list("Sent to \(company)", [
                "What you say, as text", "The name of the app and window in front", "Its buttons and text, when you give a task", "A picture of the screen, only when she needs to look",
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
