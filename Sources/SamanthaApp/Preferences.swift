import Foundation
import SamanthaCore
import SamanthaSession

/// What the user chose in Settings, apart from the AI and the profiles.
@MainActor
@Observable
final class Preferences {
    struct Values: Codable, Equatable {
        var shortcut = Shortcut.Keys.controlOption
        var hasChimes = true
        /// Every profile answers to its own name, not only the one in use.
        var everyoneAnswers = false
        var wakesByName = true
        var minutesAwake = 1
        var mayBeInterrupted = true
        var rules = ControlRules()
        /// The app for a message when the user names none.
        var writesIn: String?
        var keepsTranscripts = false
    }

    var values: Values {
        didSet {
            guard values != oldValue else { return }
            store.set(try? JSONEncoder().encode(values), forKey: "preferences")
            changed(oldValue)
        }
    }
    /// Told what they were before.
    @ObservationIgnored var changed: (Values) -> Void = { _ in }
    @ObservationIgnored private let store: UserDefaults

    init(_ store: UserDefaults = .standard) {
        self.store = store
        values = store.data(forKey: "preferences").flatMap(Self.read) ?? Values()
    }

    /// Settings saved by an older version lack what is new, which then gets its usual value. One that can't be read
    /// gets it too, and never costs the others: an app she must not look at stays on its list.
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
        (habits.mayRunCommands, habits.writesIn) = (values.rules.mayRunCommands, values.writesIn)
        return habits
    }
}
