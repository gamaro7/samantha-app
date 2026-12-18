import SamanthaBrain
import SamanthaControl
import SamanthaCore
import SamanthaSession
import SwiftUI

@MainActor
package enum Pictures {
    package static func pills(_ profile: Profile, _ scheme: ColorScheme) -> NSImage? {
        let pills: [Pill] = [
            Pill(hearing: LiveText()),
            Pill(hearing: LiveText(settled: ["Search", "for", "trains", "to", "Florence"], changing: ["on", "fri"])),
            Pill(hearing: LiveText(final: "I would like to know whether there is any direct train from Rome to Florence on Friday morning, and if not, what the fastest way is to get there before noon")),
            Pill(.thinking, "Thinking", button: .stop),
            Pill(.speaking, "You have two meetings left, Theodore. Nothing scary.", button: .skip),
            Pill(.muted, "Microphone off", button: .unmute),
            Pill(.problem, "No internet. Instant commands still work.", button: .dismiss),
            Pill(.acting, "Downloading my ears and voice", detail: "212 of 920 MB, once only", fraction: 0.23),
            AppModel.Problem.microphoneRefused.pill,
            AppModel.Problem.oldSamantha.pill,
            Pill(asking: Question("Send this to Priya in Messages?", detail: "Running ten minutes late. Start without me.", yes: "Send", no: "Don’t send")),
            Pill(asking: Question("Delete “Budget 2025.xlsx”?", yes: "Delete", no: "Keep it", needsHand: true)),
            Pill(.acting, "Typing in Search", detail: "Step 3", button: .stop),
            Pill(.paused, "Paused while you use the Mac", button: .carryOn),
            Pill(Session.limitReached),
            Pill(Session.Notice("Your AI didn’t accept the key or sign-in.", .signIn)),
            Pill(asking: Question(
                "Send this in Grok Build?", detail: (1...14).map { "\($0). Fix the failing test in part \($0) and explain what was wrong with it." }.joined(separator: "\n"),
                yes: "Send", no: "Don’t send")),
            .typing,
        ]
        let sheet = VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: MenuBarItem.icon(Accent(profile.accentColor), isMuted: false, isFilled: false))
                Image(nsImage: MenuBarItem.icon(Accent(profile.accentColor), isMuted: false, isFilled: true))
                Image(nsImage: MenuBarItem.icon(Accent(profile.accentColor), isMuted: true, isFilled: false))
            }
            ForEach(pills.indices, id: \.self) { PillView(pill: pills[$0], profile: profile) }
        }
        .padding(24)
        .frame(width: 560)
        .background(scheme == .dark ? Color(white: 0.22) : Color(white: 0.8))
        .environment(\.colorScheme, scheme)
        .environment(\.isGlassAvailable, false)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        return renderer.nsImage
    }

    package static func windows(_ store: ProfileStore, _ scheme: ColorScheme) -> [(name: String, image: NSImage)] {
        let model = AppModel(store)
        var server = Connection(.other)
        (server.address, server.model, server.smartModel) = ("http://example.com:11434", "qwen3-vl:2b", "")
        let problem = AISettings.describe(CompatibleBrain.Server.AddressProblem.notEncrypted)
        let busy = AISettings(picture: Connection(.deepSeek), connected: [.deepSeek, .chatGPT], draft: server, problem: problem)

        var pictures = SettingsPane.allCases.map { pane in
            let place = SettingsWindow.Place()
            place.pane = pane
            return ("settings-\(pane.rawValue.lowercased())", draw(SettingsView(model: model, place: place), scheme))
        }
        pictures.append(("settings-ai-busy", draw(AIPane(ai: busy, spent: Spent()).frame(width: 540, height: 620), scheme)))
        let old = FileManager.default.temporaryDirectory.appending(path: ".samantha")
        let leftovers = Leftovers(
            parts: [.init(name: "Speech services", url: old.appending(path: "services")), .init(name: "Transcripts in plain text", url: old.appending(path: "conversation.log")),
                    .init(name: "Logs", url: old.appending(path: "logs")), .init(name: "Background service whisper", url: old.appending(path: "com.samantha.whisper.plist"))],
            bytes: 3_456_000_000, otherPrograms: [.tool(uninstall: "uv tool uninstall samantha"), .claudeCode, .cursor])
        pictures.append(("settings-general-earlier", draw(GeneralPane(model: model, preferences: model.preferences, leftovers: leftovers).frame(width: 540, height: 620), scheme)))
        pictures.append(("editor", draw(ProfileEditor(model: model, original: store.profiles[0]), scheme)))
        pictures.append(("editor-new", draw(ProfileEditor(model: model, original: store.copy(of: store.profiles[1]), isNew: true, wakePhrase: "Hey Friday"), scheme)))
        for step in 0..<4 {
            let place = SetupWindow.Place()
            place.step = step
            if step == 0 { place.news = "I brought over the settings of the earlier version. These aren’t needed any more: injection_mode." }
            model.download = step == 2 ? .init(done: 615_000_000, total: 863_000_000, hearing: 483_000_000) : nil
            pictures.append(("setup-\(step + 1)", draw(SetupView(model: model, place: place), scheme)))
        }
        return pictures
    }

    package static func marks(_ profile: Profile, _ scheme: ColorScheme) -> NSImage? {
        let marks: [Computer.Mark] = [
            .number(7, CGRect(x: 30, y: 30, width: 90, height: 26)), .target(CGRect(x: 180, y: 30, width: 110, height: 30)),
            .label("Press Search to see the trains", CGRect(x: 60, y: 120, width: 120, height: 30)), .circle(CGPoint(x: 400, y: 80), radius: 40),
            .arrow(CGPoint(x: 250, y: 200), CGPoint(x: 380, y: 130)),
        ]
        let size = CGSize(width: 520, height: 240)
        let renderer = ImageRenderer(
            content: MarksView(marks: marks, area: CGRect(origin: .zero, size: size), profile: profile).frame(width: size.width, height: size.height)
                .background(scheme == .dark ? Color(white: 0.15) : Color(white: 0.95)).environment(\.colorScheme, scheme))
        renderer.scale = 2
        return renderer.nsImage
    }

    private static func draw(_ view: some View, _ scheme: ColorScheme) -> NSImage {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: .now + 0.3)
        let drawn = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: drawn)
        let image = NSImage(size: host.bounds.size)
        image.addRepresentation(drawn)
        return image
    }
}
