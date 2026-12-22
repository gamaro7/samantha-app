import AppKit
import SamanthaBrain
import SamanthaCore
import SamanthaRemote
import SamanthaSpeech
import ServiceManagement
import SwiftUI

extension PhoneSetting {
    static let asking = [(false, "Risky actions"), (true, "Every action")]
    static let paces = [(false, "Normal"), (true, "Slow")]
    static let thinking = [(false, "Fast"), (true, "Smart")]
    static let histories = [(7, "A week"), (30, "A month"), (365, "A year"), (0, "Off")]
    static let awake = [1, 5, 30].map { ($0, $0 == 1 ? "1 minute" : "\($0) minutes") }
    static let anyApp = "Any app", namedApp = "The app you name", noLimit = "Off"

    static func onOff(_ isOn: Bool) -> String { isOn ? "On" : "Off" }

    static func name<Value: Equatable>(of value: Value, in choices: [(Value, String)]) -> String { choices.first { $0.0 == value }?.1 ?? "" }

    static func tokens(_ count: Int) -> String { "\(count.formatted()) tokens" }

    static func dailyLimits(around limit: Int?) -> [Int] {
        let usual = [100_000, 250_000, 500_000, 1_000_000, 2_500_000]
        return limit.map { usual.contains($0) ? usual : (usual + [$0]).sorted() } ?? usual
    }

    static func shortcut(_ keys: Shortcut.Keys, isTaken: Bool) -> Self {
        Self(.general, "Shortcut", note: isTaken ? "macOS or another app uses these keys. Choose others." : "Tap to talk, hold to push to talk, tap twice to type",
            .choice, value: keys.name, options: Shortcut.Keys.allCases.map(\.name))
    }

    static func openAtLogin(_ isOn: Bool, problem: String? = nil) -> Self {
        Self(.general, "Open at login", note: problem ?? "Starts again after you restart the Mac", .toggle, value: onOff(isOn))
    }

    static func keepAwake(_ isOn: Bool, _ she: String) -> Self {
        Self(.general, "Keep this Mac awake", note: "It doesn’t go to sleep by itself while \(she) runs, also on battery. The display still turns off", .toggle, value: onOff(isOn))
    }

    static func chimes(_ isOn: Bool, _ she: String) -> Self { Self(.general, "Chimes", note: "When \(she) wakes, sleeps, asks or is stopped", .toggle, value: onOff(isOn)) }

    static func menuBarOnly(_ isOn: Bool) -> Self { Self(.general, "Menu bar only", note: "No pill. The icon moves, and a click shows the words", .toggle, value: onOff(isOn)) }

    static func position(_ values: Preferences.Values, _ she: String) -> Self {
        Self(.general, "Position", note: "Where \(she) shows on the screen you are using", .choice, value: values.pillPlace.name, options: PillPlace.allCases.map(\.name), isDisabled: values.isMenuBarOnly)
    }

    static func size(_ values: Preferences.Values) -> Self {
        Self(.general, "Size", .choice, value: values.pillSize.name, options: PillSize.allCases.map(\.name), isDisabled: values.isMenuBarOnly)
    }

    static func profile(_ profile: Profile, of all: [Profile]) -> Self { Self(.profiles, "Profile", .profile, value: profile.name, options: all.map(\.name)) }

    static func callsYou(_ profile: Profile) -> Self {
        Self(.profiles, "Calls you", note: "Put a comma between two names", .text, value: profile.callsYou.joined(separator: ", "), group: profile.name)
    }

    static func fields(of profile: Profile) -> [Self] {
        let colour = ProfileEditor.colours.first { $0.1 == profile.accentColor }?.0 ?? "Its own"
        let colours = ProfileEditor.colours.map(\.0) + (colour == "Its own" ? [colour] : [])
        return [
            Self(.profiles, "Name", .text, value: profile.name, group: profile.name), .callsYou(profile),
            Self(.profiles, "Voice", .choice, value: SpokenVoice[profile.voice].map(ProfileEditor.name) ?? profile.voice, options: SpokenVoice.all.map(ProfileEditor.name), group: profile.name),
            Self(.profiles, "Colour", .choice, value: colour, options: colours, group: profile.name),
            Self(.profiles, "Wake phrase", note: "Changes only at the Mac, where it hears the new phrase three times", .info, value: profile.wakePhrase, group: profile.name, isAtMacOnly: true),
            Self(.profiles, "Personality", .paragraph, value: profile.personality, group: profile.name),
            Self(.profiles, "How it speaks", .paragraph, value: profile.speakingRules, group: profile.name),
        ]
    }

    static func moreThanOne(_ isOn: Bool) -> Self {
        Self(.profiles, "Let more than one answer", note: "Each answers to its own name. This can wake them by mistake more often", .toggle, value: onOff(isOn))
    }

    static func wakePhrase(_ isOn: Bool, _ phrase: String) -> Self {
        Self(.voice, "Wake phrase", note: isOn ? "Listens for “\(phrase)” on this Mac only" : "The microphone is off until you use the shortcut", .toggle, value: onOff(isOn))
    }

    static func stayAwake(_ minutes: Int, goodbye: String) -> Self {
        Self(.voice, "Stay awake for", note: "After you stop talking. Say “\(goodbye)” to end sooner", .choice, value: name(of: minutes, in: awake), options: awake.map(\.1))
    }

    static func interrupt(_ isOn: Bool, _ profile: Profile) -> Self {
        let (she, her) = (profile.pronouns.subject, profile.pronouns.object)
        return Self(.voice, "Interrupt by talking", note: isOn ? "Talk over \(her) and \(she) goes quiet" : "Only “stop”, \(profile.name) and the shortcut end what \(she) says",
            .toggle, value: onOff(isOn))
    }

    static var microphone: Self { Self(.voice, "Microphone", .info, value: AudioEngine.microphoneName ?? "None", isAtMacOnly: true) }

    static var speaker: Self { Self(.voice, "Speaker", .info, value: AudioEngine.speakerName ?? "None", isAtMacOnly: true) }

    static func aiInUse(_ connection: Connection?) -> Self {
        Self(.ai, "AI in use", note: "Keys are added at the Mac, and stay there", .info, value: connection?.provider.name ?? "None", isAtMacOnly: true)
    }

    static func fastOrSmart(_ connection: Connection?) -> Self {
        Self(.ai, "Fast or smart", note: "Moves to Smart by itself after two failed tries", .choice, value: name(of: connection?.isSmart ?? false, in: thinking),
            options: thinking.map(\.1), isDisabled: connection == nil)
    }

    static func usedToday(_ tokens: Int) -> Self { Self(.ai, "Used today", .info, value: Self.tokens(tokens)) }

    static func dailyLimit(_ limit: Int?) -> Self {
        Self(.ai, "Daily limit", note: "Instant commands still work when it is reached", .choice, value: limit.map(tokens) ?? noLimit,
            options: [noLimit] + dailyLimits(around: limit).map(tokens))
    }

    static func askBefore(_ everyTime: Bool) -> Self {
        Self(.control, "Ask before", note: "Deleting, paying and passwords always ask, and need a click", .choice, value: name(of: everyTime, in: asking), options: asking.map(\.1))
    }

    static func workIn(_ app: String?, apps: [String], _ she: String) -> Self {
        Self(.control, "Work in", note: "With one app chosen, \(she) does nothing in the others", .choice, value: app ?? anyApp, options: [anyApp] + apps)
    }

    static func pace(_ isSlow: Bool, _ she: String) -> Self {
        Self(.control, "Pace", note: "Slow shows each place for a moment before \(she) acts there", .choice, value: name(of: isSlow, in: paces), options: paces.map(\.1))
    }

    static func writeIn(_ app: String?, apps: [String]) -> Self {
        Self(.control, "Write messages in", note: "With one app chosen, you don’t have to name it", .choice, value: app ?? namedApp, options: [namedApp] + apps)
    }

    static func returnToApp(_ isOn: Bool, _ she: String) -> Self { Self(.control, "Return to your app", note: "After \(she) wrote in another one", .toggle, value: onOff(isOn)) }

    static func terminal(_ isOn: Bool, _ she: String) -> Self {
        Self(.control, "Terminal commands", note: "\(she.capitalized) shows the command and always asks first", .toggle, value: onOff(isOn))
    }

    static func neverSeen(_ apps: [String], _ she: String) -> Self {
        Self(.control, "Apps \(she) never looks at", note: "Password managers, always", .list, value: "", options: apps, action: "Remove")
    }

    static func knows(_ lessons: [String], _ she: String) -> Self { Self(.learned, "What \(she) knows", .list, value: "", options: lessons, action: "Forget") }

    static func learns(_ isOn: Bool, _ she: String) -> Self {
        Self(.learned, "Learn from what \(she) does", note: "When a task works, \(she) keeps the steps, so next time \(she) knows which app and which way you mean", .toggle, value: onOff(isOn))
    }

    static func cover(_ look: Cover.Look) -> Self {
        Self(.remote, "Cover", note: "Hides every screen from the device’s first request. A touch at the Mac locks it", .choice, value: look.rawValue, options: Cover.Look.allCases.map(\.rawValue))
    }

    static func macPassword(isSaved: Bool) -> Self {
        Self(.remote, "Mac’s password", note: isSaved ? "Sealed on this Mac. Unlocks it from your device" : "Not saved, so your device can’t unlock this Mac", .info, value: "", isAtMacOnly: true)
    }

    static func permission(_ permission: Permission, isAllowed: Bool) -> Self {
        Self(.permissions, permission.rawValue, note: permission.why, .info, value: isAllowed ? "Allowed" : "Not allowed", isAtMacOnly: true)
    }

    static func keepHistory(_ days: Int, _ name: String) -> Self {
        Self(.privacy, "Keep history",
            note: "Your conversations and actions, day by day, on this Mac only. \(name) looks things up in it when you ask about earlier. Anything said about a password or code is left out, and card numbers are hidden. Older days are deleted",
            .choice, value: Self.name(of: days, in: histories), options: histories.map(\.1))
    }

    static func remembers(_ isOn: Bool, _ name: String) -> Self {
        Self(.privacy, "Remember past conversations", note: "When a conversation ends, \(name) keeps a short note of it, to pick up where you left off", .toggle, value: onOff(isOn))
    }

    static func deleteMyData(problem: String? = nil) -> Self {
        Self(.privacy, "Delete my data", note: problem ?? "Removes models, keys, settings, history, memories, what was learned, your own profiles, paired devices and the Mac’s password", .info, value: "", isAtMacOnly: true)
    }
}

extension AppModel {
    func phoneSettings() async -> [PhoneSetting] {
        let lessons = await lessons.all.map(\.when)
        let values = preferences.values, profile = status.profile, she = profile.pronouns.subject, apps = ControlPane.apps(values)
        return [
            .shortcut(values.shortcut, isTaken: problem == .shortcutTaken), .openAtLogin(SMAppService.mainApp.status == .enabled), .keepAwake(values.keepsMacAwake, she), .chimes(values.hasChimes, she),
            .menuBarOnly(values.isMenuBarOnly), .position(values, she), .size(values), PhoneSetting(.general, "Version", .info, value: Updates.current),
            .profile(profile, of: profiles), .moreThanOne(values.everyoneAnswers),
            .wakePhrase(values.wakesByName, profile.wakePhrase), .stayAwake(values.minutesAwake, goodbye: profile.goodbye), .interrupt(values.mayBeInterrupted, profile), .microphone, .speaker,
            .aiInUse(ai.connection), .fastOrSmart(ai.connection), .usedToday(spent.tokens), .dailyLimit(spent.limit),
            .askBefore(values.rules.asksEveryTime), .workIn(values.rules.onlyApp, apps: apps, she), .pace(values.rules.isSlow, she), .writeIn(values.writesIn, apps: apps),
            .returnToApp(values.rules.goesBack, she), .terminal(values.rules.mayRunCommands, she), .neverSeen(values.rules.neverSeen.map(ControlPane.name).sorted(), she),
            .cover(values.coverLook), .macPassword(isSaved: remote.password.isSaved), .learns(values.learns, she), .knows(lessons, she),
        ] + profiles.flatMap(PhoneSetting.fields) + Permission.allCases.map { .permission($0, isAllowed: allowed.contains($0)) } + [.keepHistory(values.historyDays, profile.name), .remembers(values.remembers, profile.name), .deleteMyData()]
    }
}

@MainActor @ViewBuilder func rowTitle(_ row: PhoneSetting, isProblem: Bool = false) -> some View {
    Text(row.label)
    if isProblem { Text(row.note ?? "").foregroundStyle(.red) } else { Text(row.note ?? "") }
}
