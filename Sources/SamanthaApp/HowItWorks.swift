import AppKit
import SamanthaCore
import SamanthaRemote
import SwiftUI

struct HowItWorks: View {
    let model: AppModel
    var isInSettings = false

    var body: some View {
        let profile = model.status.profile, keys = model.preferences.values.shortcut.name, wakes = model.preferences.values.wakesByName
        let awake = PhoneSetting.name(of: model.preferences.values.minutesAwake, in: PhoneSetting.times), she = profile.pronouns.subject, her = profile.pronouns.object
        Form {
            Section("Talking to \(profile.name)") {
                if wakes {
                    row("waveform", "Say “\(profile.wakePhrase)”", "Then ask in English, in your own words. \(profile.name) listens until you pause.")
                }
                row("keyboard", wakes ? "Or press \(keys)" : "Press \(keys)", "Tap to talk, hold while you speak, or tap twice to type. While muted, a tap types." + (wakes ? "" : " Ask in English, in your own words."))
                row("moon.zzz", "Say “\(profile.goodbye)”", "\(she.capitalized) goes back to sleep, and also sleeps after \(awake) of quiet.")
                row("display", "Face to Face", "Leave this Mac alone, or say “show yourself”, and \(she) fills the screen. Move the mouse or press a key to get it back. Settings, General has the choices.")
                row("lock.shield", "Cover or lock this Mac", "Say “cover the screen”, or “I’m leaving” and yes, and every screen is hidden until someone touches this Mac, which locks it. Or say “lock the Mac”. The microphone is off until you’re back.")
                row("bolt", "Instant commands", "Said on their own, “scroll down”, “open Safari” or “new tab” happen at once on this Mac. Anything more goes to your AI.")
            }
            Section("While \(she) works") {
                row("hand.raised", "Say “Stop”, or press Esc twice", "\(she.capitalized) stops whatever \(she) is doing. While \(she) is busy, Esc only goes to \(her).")
                row("checkmark.shield", "\(she.capitalized) asks first", "Deleting, paying and other risky steps wait for your yes.")
                row("lightbulb", "Teach \(her)", "Say “Remember that my list is the Shopping note in Notes”. Settings, Learned shows what \(she) knows.")
            }
            Section {
                row("lock", "Your voice stays on this Mac", "Your words go to your AI as text, with the app in front and \(profile.pronouns.possessive) notes. When a request needs it, the screen goes too. Settings, Privacy shows more.")
                row("clock", "\(she.capitalized) remembers", "Ask “What did I tell Amy yesterday?” and \(she) looks it up. History, in the menu bar, shows it all. Clear it, or forget any note.")
                row("menubar.rectangle", "Find \(her) in the menu bar", "The icon moves with what \(she) does. Click it to read the words, mute \(her), type a request or open Settings. For a pill on the screen instead, turn off Menu bar only in Settings, General.")
            }
            if isInSettings, let repository = Updates.repository, let guide = URL(string: "https://github.com/\(repository)#readme") {
                Section {
                    LabeledContent {
                        Link("Open the guide", destination: guide)
                    } label: {
                        Text("More help")
                        Text("Every voice command, setup, AI choices and privacy, on GitHub")
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ symbol: String, _ title: String, _ detail: String) -> some View {
        Label {
            Text(title)
            Text(detail)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 22)
        }
        .padding(.vertical, 2)
    }
}
