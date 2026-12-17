import Foundation
import SamanthaBrain

/// The tokens used today, and the user's own limit for a day. Only numbers are kept, and only today's.
@MainActor
@Observable
final class Spent {
    private(set) var tokens: Int
    private var day: String
    /// Nil without a limit. Raising it counts for today.
    var limit: Int? { didSet { UserDefaults.standard.set(limit ?? 0, forKey: "dailyLimit") } }
    private var extra = 0

    private static var today: String { Date.now.formatted(.iso8601.year().month().day()) }

    init() {
        let day = UserDefaults.standard.string(forKey: "spentDay") ?? ""
        self.day = day
        limit = UserDefaults.standard.integer(forKey: "dailyLimit").nonZero
        tokens = day == Self.today ? UserDefaults.standard.integer(forKey: "spentTokens") : 0
    }

    func add(_ usage: Usage) {
        startDay()
        tokens += usage.input + usage.output
        UserDefaults.standard.set(day, forKey: "spentDay")
        UserDefaults.standard.set(tokens, forKey: "spentTokens")
    }

    private func startDay() {
        if day != Self.today { (day, tokens, extra) = (Self.today, 0, 0) }
    }

    var isLimitReached: Bool {
        startDay()
        return limit.map { tokens >= $0 + extra } ?? false
    }

    /// As much again, until midnight.
    func raiseLimit() { extra += limit ?? 0 }
}

extension Int {
    fileprivate var nonZero: Int? { self == 0 ? nil : self }
}
