import Foundation
import SamanthaBrain

@MainActor
@Observable
final class Spent {
    private(set) var tokens: Int
    private var day: String
    var limit: Int? { didSet { UserDefaults.standard.set(limit ?? 0, forKey: "dailyLimit") } }
    private var extra = 0

    private static var today: String { Date.now.day }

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

    func raiseLimit() { extra += limit ?? 0 }

    var todaysLimit: Int { (limit ?? 0) + extra }
}

extension Int {
    fileprivate var nonZero: Int? { self == 0 ? nil : self }
}
