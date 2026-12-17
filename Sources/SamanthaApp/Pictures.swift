import SamanthaBrain
import SamanthaCore
import SamanthaSession
import SwiftUI

/// The pill in every state, as a picture, to check its look without running the app. Only the bench uses this.
/// Glass can't be drawn outside a window, so the pills here have a plain surface.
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

    /// The AI settings, as they are at first and while a server is being set up.
    package static func settings(_ scheme: ColorScheme) -> [NSImage] {
        var server = Connection(.other)
        (server.address, server.model, server.smartModel) = ("http://example.com:11434", "qwen3-vl:2b", "")
        let problem = AISettings.describe(CompatibleBrain.Server.AddressProblem.notEncrypted)
        return [
            AISettings(picture: Connection(), connected: []),
            AISettings(picture: Connection(), connected: [.claude, .chatGPT], draft: server, problem: problem),
        ].map { ai in
            // A form can only be drawn by a real window, which never comes on screen.
            let host = NSHostingView(rootView: AIPane(ai: ai, spent: Spent()).background(Color(nsColor: .windowBackgroundColor)).environment(\.colorScheme, scheme))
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
}
