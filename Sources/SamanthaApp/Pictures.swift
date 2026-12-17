import SamanthaCore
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
}
