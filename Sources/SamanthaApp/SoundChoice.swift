import SamanthaCore
import SamanthaRemote
import SamanthaSpeech

struct ChosenDevice: Codable, Equatable {
    let device: SoundDevice
    var usesMacs = false
}

extension Preferences.Values {
    subscript(use: SoundUse) -> ChosenDevice? {
        get { use == .microphone ? microphone : speaker }
        set { if use == .microphone { microphone = newValue } else { speaker = newValue } }
    }

    var sound: AudioEngine.Chosen { .init(microphone: heldTo(.microphone)?.uid, speaker: heldTo(.speaker)?.uid) }

    func heldTo(_ use: SoundUse) -> SoundDevice? { self[use].flatMap { $0.usesMacs ? nil : $0.device } }
}

extension PhoneSetting {
    static let sameAsMac = "Same as the Mac"

    static func sound(_ use: SoundUse, _ values: Preferences.Values, _ devices: SoundDevices, _ she: String) -> Self {
        let chosen = values[use], choices = soundChoices(use, values, devices), isAway = chosen.map { devices[use].find($0.device.uid) == nil } ?? false
        let without = chosen?.usesMacs == true ? "uses the Mac’s for now" : use == .microphone ? "can’t hear you" : "answers in words"
        return Self(.voice, use.rawValue, note: isAway ? "Not connected, so \(she) \(without)" : nil, .choice,
            value: choices.first { $0.0?.uid == chosen?.device.uid }?.1 ?? sameAsMac, options: choices.map(\.1))
    }

    static func soundChoices(_ use: SoundUse, _ values: Preferences.Values, _ devices: SoundDevices) -> [(SoundDevice?, String)] {
        let side = devices[use], away = values[use].map { [$0.device] }?.filter { side.find($0.uid) == nil } ?? []
        var seen: [String: Int] = [:]
        return [(nil, sameAsMac + (side.macs.map { " (\($0.name))" } ?? ""))] + (side.all + away).map { device in
            seen[device.name, default: 0] += 1
            return (device, seen[device.name] == 1 ? device.name : "\(device.name) \(seen[device.name, default: 0])")
        }
    }
}

extension AppModel {
    func absent(_ use: SoundUse) -> SoundDevice? { preferences.values.heldTo(use).flatMap { soundDevices[use].find($0.uid) == nil ? $0 : nil } }

    func soundRow(_ use: SoundUse, _ she: String) -> SettingRow {
        let values = preferences.values
        return SettingRow(.sound(use, values, soundDevices, she), toldAs: values[use] == nil ? PhoneSetting.sameAsMac : "one the user chose") { [weak self] name in
            guard let self, let chosen = PhoneSetting.soundChoices(use, preferences.values, soundDevices).first(where: { $0.1 == name }) else { return nil }
            choose(chosen.0, as: use)
            return nil
        }
    }

    func choose(_ device: SoundDevice?, as use: SoundUse) { preferences.values[use] = device.map { ChosenDevice(device: $0) } }

    func useMacs() {
        guard case .notConnected(_, let name) = lostDevice else { return }
        var values = preferences.values
        for use in SoundUse.allCases where absent(use)?.name == name { values[use]?.usesMacs = true }
        preferences.values = values
    }
}
