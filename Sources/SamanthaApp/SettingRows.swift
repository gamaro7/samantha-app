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
    static let histories = [(7, "A week"), (30, "A month"), (365, "A year"), (0, "Off")]
    static let times = [5, 15, 30, 60, 300, 900, 1_800, 3_600, 10_800, 18_000].map { (Double($0) / 60, time($0)) }
    static let anyApp = "Any app", namedApp = "The app you name", noLimit = "Off"

    static func closestTime(to minutes: Double) -> Double { times.map(\.0).min { abs($0 - minutes) < abs($1 - minutes) } ?? minutes }

    private static func time(_ seconds: Int) -> String {
        let (number, unit) = seconds < 60 ? (seconds, "second") : seconds < 3_600 ? (seconds / 60, "minute") : (seconds / 3_600, "hour")
        return "\(number) \(unit)\(number == 1 ? "" : "s")"
    }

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
        Self(.general, "Keep this Mac awake", note: "While \(she) runs, it doesn’t sleep, turn off its display or lock by itself, also on battery", .toggle, value: onOff(isOn))
    }

    static func faceToFace(_ isOn: Bool, _ profile: Profile) -> Self {
        Self(.general, "Face to Face", note: "When you leave this Mac, \(profile.name) fills the screen. \(profile.pronouns.subject.capitalized) still listens, talks and works. Touch the mouse or a key to get your screen back",
            .toggle, value: onOff(isOn))
    }

    static func comesUpAfter(_ values: Preferences.Values) -> Self {
        Self(.general, "Comes up after", note: "Without anyone touching this Mac", .choice, value: name(of: values.faceAfter, in: times), options: times.map(\.1), until: values.hasFace ? nil : "Face to Face is on")
    }

    static func showTheWork(_ values: Preferences.Values, _ profile: Profile) -> Self {
        Self(.general, "Show the work", note: "The window \(profile.name) is working in, live. Off shows \(profile.pronouns.object) instead", .toggle, value: onOff(values.showsWork), until: values.hasFace ? nil : "Face to Face is on")
    }

    static func chimes(_ isOn: Bool, _ she: String) -> Self { Self(.general, "Chimes", note: "When \(she) wakes, sleeps, asks or is stopped", .toggle, value: onOff(isOn)) }

    static func menuBarOnly(_ isOn: Bool) -> Self { Self(.general, "Menu bar only", note: "No pill. The icon moves, and a click shows the words", .toggle, value: onOff(isOn)) }

    static func position(_ values: Preferences.Values, _ she: String) -> Self {
        Self(.general, "Position", note: "Where \(she) shows on the screen you are using", .choice, value: values.pillPlace.name, options: PillPlace.allCases.map(\.name), until: values.isMenuBarOnly ? "Menu bar only is off" : nil)
    }

    static func size(_ values: Preferences.Values) -> Self {
        Self(.general, "Size", .choice, value: values.pillSize.name, options: PillSize.allCases.map(\.name), until: values.isMenuBarOnly ? "Menu bar only is off" : nil)
    }

    static func profile(_ profile: Profile, of all: [Profile]) -> Self { Self(.profiles, "Character", .profile, value: profile.name, options: all.map(\.name)) }

    static func callsYou(_ profile: Profile) -> Self {
        Self(.profiles, "Calls you", note: "Put a comma between two names", .text, value: profile.callsYou.joined(separator: ", "), group: profile.name)
    }

    static func moreThanOne(_ isOn: Bool) -> Self {
        Self(.profiles, "Let more than one answer", note: "Each answers to its own name. This can wake them by mistake more often", .toggle, value: onOff(isOn))
    }

    static func wakePhrase(_ isOn: Bool, _ phrase: String) -> Self {
        Self(.voice, "Wake phrase", note: isOn ? "Listens for “\(phrase)” on this Mac only" : "The microphone is off until you use the shortcut", .toggle, value: onOff(isOn))
    }

    static func stayAwake(_ minutes: Double, goodbye: String) -> Self {
        Self(.voice, "Stay awake for", note: "After you stop talking. Say “\(goodbye)” to end sooner", .choice, value: name(of: minutes, in: times), options: times.map(\.1))
    }

    static func interrupt(_ isOn: Bool, _ profile: Profile) -> Self {
        let (she, her) = (profile.pronouns.subject, profile.pronouns.object)
        return Self(.voice, "Interrupt by talking", note: isOn ? "Talk over \(her) and \(she) goes quiet" : "Only “stop”, \(profile.name) and the shortcut end what \(she) says",
            .toggle, value: onOff(isOn))
    }

    static func aiInUse(_ connection: Connection?) -> Self {
        Self(.ai, "AI in use", note: "Keys are added at the Mac, and stay there", .info, value: connection?.provider.name ?? "None", isAtMacOnly: true)
    }

    static func levels(of connection: Connection?) -> [(String?, String)] {
        [(nil, "Off")] + (connection?.levels ?? []).map { ($0, $0 == "xhigh" ? "Extra high" : $0.prefix(1).uppercased() + $0.dropFirst()) }
    }

    static func thinking(_ connection: Connection?) -> Self {
        let levels = levels(of: connection), canThink = connection == nil || levels.count > 1
        return Self(.ai, "Thinking", note: canThink ? "Off is fastest. Turns on by itself after two failed tries" : "The AI in use can’t think", .choice,
            value: name(of: connection?.level, in: levels), options: levels.map(\.1), until: connection == nil ? "an AI is connected" : canThink ? nil : "the AI in use can think")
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

    static func cover(_ values: Preferences.Values) -> Self {
        let hides = "Hides every screen from the device’s first request until a touch at the Mac, which locks it"
        return Self(.remote, "Cover", note: values.hasCover ? hides : "Anyone near this Mac sees its screens while a device uses it. A touch locks it, and so does the end of the visit", .toggle, value: onOff(values.hasCover))
    }

    static func coverShows(_ values: Preferences.Values) -> Self {
        Self(.remote, "Cover shows", .choice, value: values.coverLook.rawValue, options: Cover.Look.allCases.map(\.rawValue), until: values.hasCover ? nil : "Cover is on")
    }

    static func macPassword(isSaved: Bool) -> Self {
        Self(.remote, "Mac’s password", note: isSaved ? "Sealed on this Mac. Unlocks it from your device" : "Not saved, so your device can’t unlock this Mac", .info, value: "", isAtMacOnly: true)
    }

    static func permission(_ permission: Permission, isAllowed: Bool) -> Self {
        Self(.permissions, permission.name, note: permission.why, .info, value: isAllowed ? "Allowed" : "Not allowed", isAtMacOnly: true)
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
        Self(.privacy, "Delete my data", note: problem ?? "Removes models, keys, settings, history, memories, what was learned, your own characters, paired devices and the Mac’s password", .info, value: "", isAtMacOnly: true)
    }
}

struct SettingRow {
    let shown: PhoneSetting
    var toldAs: String?
    var set: (@MainActor (String) async -> String?)?

    init(_ shown: PhoneSetting, toldAs: String? = nil, _ set: (@MainActor (String) async -> String?)? = nil) { (self.shown, self.toldAs, self.set) = (shown, toldAs, set) }

    var told: OwnSetting? {
        guard let pane = SettingsPane(rawValue: shown.pane) else { return nil }
        return OwnSetting(pane, shown.label, toldAs ?? shown.value, note: shown.note ?? "", until: shown.until)
    }
}

struct ProfileField {
    let shown: PhoneSetting
    let set: (inout Profile, String) -> Void

    private init(_ shown: PhoneSetting, _ set: @escaping (inout Profile, String) -> Void = { _, _ in }) { (self.shown, self.set) = (shown, set) }

    static func all(of profile: Profile) -> [Self] {
        let group = profile.name, colour = ProfileEditor.colours.first { $0.1 == profile.accentColor }?.0 ?? "Its own"
        let colours = ProfileEditor.colours.map(\.0) + (colour == "Its own" ? [colour] : [])
        let voice = SpokenVoice[profile.voice].map(ProfileEditor.name) ?? profile.voice
        return [
            Self(PhoneSetting(.profiles, "Name", .text, value: profile.name, group: group)) { $0.rename(to: $1.trimmingCharacters(in: .whitespaces)) },
            Self(.callsYou(profile)) { $0.callsYou = ProfileEditor.names(in: $1) },
            Self(PhoneSetting(.profiles, "Voice", .choice, value: voice, options: SpokenVoice.all.map(ProfileEditor.name), group: group)) { profile, name in
                if let voice = SpokenVoice.all.first(where: { ProfileEditor.name(of: $0) == name }) { profile.voice = voice.id }
            },
            Self(PhoneSetting(.profiles, "Colour", .choice, value: colour, options: colours, group: group)) { profile, name in
                if let colour = ProfileEditor.colours.first(where: { $0.0 == name }) { profile.accentColor = colour.1 }
            },
            Self(PhoneSetting(.profiles, "Wake phrase", note: "Changes only at the Mac, where it hears the new phrase three times", .info, value: profile.wakePhrase, group: group, isAtMacOnly: true)),
            Self(PhoneSetting(.profiles, "Personality", .paragraph, value: profile.personality, group: group)) { $0.personality = $1 },
            Self(PhoneSetting(.profiles, "How it speaks", .paragraph, value: profile.speakingRules, group: group)) { $0.speakingRules = $1 },
        ]
    }
}

extension AppModel {
    func settingRows(forAI: Bool = false) async -> [SettingRow] {
        let learned = forAI ? [] : await lessons.all
        let values = preferences.values, profile = status.profile, she = profile.pronouns.subject, apps = await ControlPane.apps(now: values)
        let general: [SettingRow?] = [
            row(.shortcut(values.shortcut, isTaken: problem == .shortcutTaken), \.shortcut, Shortcut.Keys.allCases.map { ($0, $0.name) }),
            SettingRow(.openAtLogin(login.isOn)) { [login] in await login.set($0 == "On") },
            row(.keepAwake(values.keepsMacAwake, she), \.keepsMacAwake), row(.chimes(values.hasChimes, she), \.hasChimes),
            row(.faceToFace(values.hasFace, profile), \.hasFace), row(.comesUpAfter(values), \.faceAfter, PhoneSetting.times), row(.showTheWork(values, profile), \.showsWork),
            row(.menuBarOnly(values.isMenuBarOnly), \.isMenuBarOnly),
            row(.position(values, she), \.pillPlace, PillPlace.allCases.map { ($0, $0.name) }), row(.size(values), \.pillSize, PillSize.allCases.map { ($0, $0.name) }),
            SettingRow(PhoneSetting(.general, "Version", .info, value: Updates.current)),
        ]
        let speaking: [SettingRow?] = [
            SettingRow(.profile(profile, of: profiles)) { [weak self] name in self?.profiles.first { $0.name == name }.map { self?.use($0.id) }; return nil },
            row(.moreThanOne(values.everyoneAnswers), \.everyoneAnswers), row(.wakePhrase(values.wakesByName, profile.wakePhrase), \.wakesByName),
            row(.stayAwake(values.minutesAwake, goodbye: profile.goodbye), \.minutesAwake, PhoneSetting.times),
            row(.interrupt(values.mayBeInterrupted, profile), \.mayBeInterrupted), soundRow(.microphone, she), soundRow(.speaker, she),
        ]
        let thinking: [SettingRow?] = [
            SettingRow(.aiInUse(ai.connection)),
            SettingRow(.thinking(ai.connection)) { [ai] name in
                if let chosen = PhoneSetting.levels(of: ai.connection).first(where: { $0.1 == name }) { ai.setThinking(chosen.0) }
                return nil
            },
            forAI ? nil : SettingRow(.usedToday(spent.tokens)),
            SettingRow(.dailyLimit(spent.limit)) { [spent] name in spent.limit = PhoneSetting.dailyLimits(around: spent.limit).first { PhoneSetting.tokens($0) == name }; return nil },
        ]
        let working: [SettingRow?] = [
            row(.askBefore(values.rules.asksEveryTime), \.rules.asksEveryTime, PhoneSetting.asking),
            row(.workIn(values.rules.onlyApp, apps: apps, she), \.rules.onlyApp, [(nil, PhoneSetting.anyApp)] + apps.map { ($0, $0) }),
            row(.pace(values.rules.isSlow, she), \.rules.isSlow, PhoneSetting.paces),
            row(.writeIn(values.writesIn, apps: apps), \.writesIn, [(nil, PhoneSetting.namedApp)] + apps.map { ($0, $0) }),
            row(.returnToApp(values.rules.goesBack, she), \.rules.goesBack), row(.terminal(values.rules.mayRunCommands, she), \.rules.mayRunCommands),
            forAI ? nil : SettingRow(.neverSeen(values.rules.neverSeen.map(ControlPane.name).sorted(), she)) { [preferences] name in
                preferences.values.rules.neverSeen = preferences.values.rules.neverSeen.filter { ControlPane.name($0) != name }
                return nil
            },
            row(.cover(values), \.hasCover), row(.coverShows(values), \.coverLook, Cover.Look.allCases.map { ($0, $0.rawValue) }), SettingRow(.macPassword(isSaved: remote.password.isSaved)),
        ]
        let keeping: [SettingRow?] = [
            row(.learns(values.learns, she), \.learns),
            forAI ? nil : SettingRow(.knows(learned.map(\.when), she)) { [weak self] when in
                if let lesson = learned.first(where: { $0.when == when }) { await self?.forget(lesson: lesson.id) }
                return nil
            },
            row(.keepHistory(values.historyDays, profile.name), \.historyDays, PhoneSetting.histories), row(.remembers(values.remembers, profile.name), \.remembers), SettingRow(.deleteMyData()),
        ]
        return (general + speaking + thinking + working + keeping).compactMap(\.self)
            + Permission.allCases.map { SettingRow(.permission($0, isAllowed: allowed.contains($0))) } + (forAI ? [] : profiles.flatMap(ProfileField.all).map { SettingRow($0.shown) })
    }

    func ownSettings() async -> [OwnSetting] {
        let isOn = preferences.values.isRemoteOn
        return await [OwnSetting(.remote, "Remote", PhoneSetting.onOff(isOn), note: remote.summary(isOn: isOn, status.profile.name))] + settingRows(forAI: true).compactMap(\.told)
    }

    func edit(_ name: String, _ wanted: [String: String]) -> String? {
        guard var profile = profiles.first(where: { $0.name == name }) else { return "This character is gone." }
        for field in ProfileField.all(of: profile) { if let text = wanted[field.shown.label] { field.set(&profile, text) } }
        do {
            try profile.validate()
            try save(profile)
            return nil
        } catch { return ProfileEditor.describe(error) }
    }

    private func row(_ shown: PhoneSetting, _ value: WritableKeyPath<Preferences.Values, Bool>) -> SettingRow {
        row(shown, value, [true, false].map { ($0, PhoneSetting.onOff($0)) })
    }

    private func row<Value>(_ shown: PhoneSetting, _ value: WritableKeyPath<Preferences.Values, Value>, _ choices: [(Value, String)]) -> SettingRow {
        SettingRow(shown) { [preferences] name in
            if let chosen = choices.first(where: { $0.1 == name }) { preferences.values[keyPath: value] = chosen.0 }
            return nil
        }
    }
}

@MainActor func timePicker(_ minutes: Binding<Double>, _ row: PhoneSetting) -> some View {
    Picker(selection: minutes) {
        ForEach(PhoneSetting.times, id: \.0) { Text($0.1).tag($0.0) }
    } label: { rowTitle(row) }
}

@MainActor @ViewBuilder func rowTitle(_ row: PhoneSetting, isProblem: Bool = false) -> some View {
    Text(row.label)
    if let note = row.note { if isProblem { Text(note).foregroundStyle(.red) } else { Text(note) } }
}
