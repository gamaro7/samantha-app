import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaSession

@MainActor
@Observable
final class Preferences {
    struct Values: Codable, Equatable {
        var shortcut = Shortcut.Keys.controlOption
        var keepsMacAwake = true
        var hasFace = true
        var faceAfter = 5.0
        var showsWork = true
        var hasChimes = true
        var everyoneAnswers = false
        var wakesByName = true
        var minutesAwake = 5.0
        var mayBeInterrupted = true
        var microphone: ChosenDevice?
        var speaker: ChosenDevice?
        var rules = ControlRules()
        var writesIn: String?
        var historyDays = 30
        var remembers = true
        var learns = true
        var pillPlace = PillPlace.top
        var pillSize = PillSize.large
        var isMenuBarOnly = true
        var isRemoteOn = false
        var hasCover = true
        var coverLook = Cover.Look.animation
        var cover: Cover.Look? { hasCover ? coverLook : nil }
    }

    var values: Values {
        didSet {
            guard values != oldValue else { return }
            store.set(try? JSONEncoder().encode(values), forKey: "preferences")
            changed(oldValue)
        }
    }
    @ObservationIgnored var changed: (Values) -> Void = { _ in }
    @ObservationIgnored private let store: UserDefaults

    init(_ store: UserDefaults = .standard) {
        self.store = store
        var saved = store.data(forKey: "preferences").flatMap(Self.read) ?? Values()
        for time in [\Values.faceAfter, \Values.minutesAwake] { saved[keyPath: time] = PhoneSetting.closestTime(to: saved[keyPath: time]) }
        values = saved
    }

    static func read(_ data: Data) -> Values? {
        func merge(_ new: Any, over old: Any?) -> Any {
            guard let new = new as? [String: Any], let old = old as? [String: Any] else { return new }
            return old.merging(new) { merge($1, over: $0) }
        }
        func decode(_ all: [String: Any]) -> Values? {
            (try? JSONSerialization.data(withJSONObject: all)).flatMap { try? JSONDecoder().decode(Values.self, from: $0) }
        }
        guard let saved = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let usual = try? JSONEncoder().encode(Values()),
            var all = try? JSONSerialization.jsonObject(with: usual) as? [String: Any]
        else { return nil }
        for (key, value) in saved {
            var next = all
            next[key] = merge(value, over: all[key])
            if decode(next) != nil { all = next }
        }
        return decode(all)
    }

    func habits(_ profiles: [Profile]) -> Session.Habits {
        var habits = Session.Habits()
        habits.answering = values.everyoneAnswers ? Set(profiles.map(\.id)) : []
        habits.awake = .seconds(60 * values.minutesAwake)
        (habits.wakesByName, habits.mayBeInterrupted) = (values.wakesByName, values.mayBeInterrupted)
        (habits.mayRunCommands, habits.writesIn, habits.learns) = (values.rules.mayRunCommands, values.writesIn, values.learns)
        return habits
    }
}
