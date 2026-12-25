import AppKit
import SamanthaBrain
import SamanthaCore
import SwiftUI

extension SettingsPane: Identifiable {
    public var id: Self { self }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .profiles: "person.2"
        case .voice: "waveform"
        case .ai: "sparkles"
        case .control: "cursorarrow.click"
        case .remote: "iphone"
        case .learned: "lightbulb"
        case .permissions: "lock.shield"
        case .privacy: "hand.raised"
        case .help: "questionmark.circle"
        }
    }
}

@MainActor
package final class SettingsWindow {
    @MainActor @Observable final class Place {
        var pane = SettingsPane.general
        @ObservationIgnored var bringForward: () -> Void = {}
    }

    private let model: AppModel
    private let place = Place()
    private let window: AppWindow

    package init(_ model: AppModel) {
        self.model = model
        window = AppWindow("Samantha Settings", style: [.titled, .closable, .miniaturizable, .fullSizeContentView]) { [place] in SettingsView(model: model, place: place) }
        model.makeSettings = { [window] in window.make() }
        model.openSettings = { [weak self] in self?.show($0) }
        place.bringForward = { [weak self] in self?.show(nil) }
    }

    package func show(_ pane: SettingsPane?) {
        model.ai.refresh()
        Task { await model.ai.findLevels() }
        model.updates.checkDaily()
        model.lookAtLogin()
        if let pane { place.pane = pane }
        window.show()
    }
}

struct SettingsView: View {
    let model: AppModel
    @Bindable var place: SettingsWindow.Place

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(SettingsPane.allCases, selection: Binding { place.pane } set: { place.pane = $0 ?? place.pane }) { pane in
                Label(pane.rawValue, systemImage: pane.symbol).tag(pane)
            }
            .navigationSplitViewColumnWidth(170)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Group {
                switch place.pane {
                case .general: GeneralPane(model: model, preferences: model.preferences)
                case .profiles: ProfilesPane(model: model, preferences: model.preferences)
                case .voice: VoicePane(model: model, preferences: model.preferences)
                case .ai: AIPane(ai: model.ai, spent: model.spent)
                case .control: ControlPane(preferences: model.preferences, pronouns: model.status.profile.pronouns)
                case .remote: RemotePane(preferences: model.preferences, remote: model.remote, name: model.status.profile.name)
                case .learned: LearnedPane(model: model, preferences: model.preferences)
                case .permissions: PermissionList(model: model, bringForward: place.bringForward, isInSettings: true)
                case .privacy: PrivacyPane(model: model, preferences: model.preferences)
                case .help: HowItWorks(model: model, isInSettings: true)
                }
            }
            .navigationTitle(place.pane.rawValue)
        }
        .frame(width: 720, height: 670)
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct TryAgain: View {
    let problem: AppModel.Problem
    let model: AppModel
    init(_ problem: AppModel.Problem, _ model: AppModel) { (self.problem, self.model) = (problem, model) }
    var body: some View {
        LabeledContent {
            Button("Try again") { model.press(.retry) }
        } label: { Text(problem.pill.text.text).foregroundStyle(.red) }
    }
}

extension Color {
    init(profile hex: String) {
        let accent = Accent(hex)
        self.init(.sRGB, red: accent.red, green: accent.green, blue: accent.blue)
    }
}
