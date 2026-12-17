import AppKit
import SamanthaBrain
import SamanthaCore
import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general = "General", profiles = "Profiles", voice = "Voice", ai = "AI", control = "Control", privacy = "Privacy"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .profiles: "person.2"
        case .voice: "waveform"
        case .ai: "sparkles"
        case .control: "cursorarrow.click"
        case .privacy: "hand.raised"
        }
    }
}

/// Made when it is first opened, and kept.
@MainActor
final class SettingsWindow {
    @MainActor @Observable final class Place { var pane = SettingsPane.general }

    private let model: AppModel
    private let place = Place()
    private var window: NSWindow?

    init(_ model: AppModel) {
        self.model = model
        model.openSettings = { [weak self] in self?.show($0) }
    }

    private func show(_ pane: SettingsPane?) {
        Task { await model.ai.refresh() }
        model.updates.checkDaily()
        if let pane { place.pane = pane }
        if window == nil {
            let new = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(model: model, place: place)))
            (new.title, new.styleMask, new.isReleasedWhenClosed) = ("Samantha Settings", [.titled, .closable, .miniaturizable, .fullSizeContentView], false)
            new.center()
            window = new
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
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
                case .control: ControlPane(preferences: model.preferences)
                case .privacy: PrivacyPane(model: model, preferences: model.preferences)
                }
            }
            .navigationTitle(place.pane.rawValue)
        }
        .frame(width: 720, height: 520)
    }
}

/// A few quiet words below a group.
struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension Color {
    init(_ shade: Accent.RGB) { self.init(.sRGB, red: shade.red, green: shade.green, blue: shade.blue) }
    /// A profile's colour, as it can be seen here.
    init(profile hex: String, _ scheme: ColorScheme) { self.init(scheme == .dark ? Accent(hex).onDark : Accent(hex).onLight) }
}
