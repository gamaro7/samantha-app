import Foundation
import SamanthaCore

public struct Lesson: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var when: String
    public var how: String
    public var isTaught: Bool
    public var at: Date

    public init(when: String, how: String, isTaught: Bool, at: Date = .now) {
        (self.when, self.how, self.isTaught, self.at) = (when, how, isTaught, at)
    }
}

public struct Goal: Codable, Equatable, Sendable {
    public let goal: String
    public let left: String

    var written: String { "\(goal)\nLeft: \(left)" }
}

public actor Lessons {
    static let learnedKept = 100
    static let stepsKept = 8
    static let shown = 3
    static let longest = 300

    private let file: URL
    private var kept: [Lesson]
    private let goalFile: URL
    public private(set) var goal: Goal?

    public init(file: URL) {
        self.file = file
        kept = OwnFile.read([Lesson].self, from: file) ?? []
        goalFile = file.deletingLastPathComponent().appending(path: "Goal.json")
        goal = OwnFile.read(Goal.self, from: goalFile)
    }

    public func keep(goal: String, left: String) {
        let goal = Self.trimmed(goal), left = Self.trimmed(left)
        self.goal = goal.isEmpty || left.isEmpty ? nil : Goal(goal: goal, left: left)
        OwnFile.write(self.goal, to: goalFile)
    }

    public var all: [Lesson] { kept.sorted { ($0.isTaught ? 1 : 0, $0.at) > ($1.isTaught ? 1 : 0, $1.at) } }

    public func teach(when: String, how: String, at date: Date = .now) {
        let when = Self.trimmed(when), how = Self.trimmed(how)
        guard !when.isEmpty, !how.isEmpty else { return }
        kept.removeAll { $0.isTaught && $0.when.lowercased() == when.lowercased() }
        kept.append(Lesson(when: when, how: how, isTaught: true, at: date))
        store()
    }

    public func learn(from request: String, steps: [String], at date: Date = .now) {
        let when = Self.trimmed(request), how = Self.trimmed(steps.prefix(Self.stepsKept).joined(separator: ", "))
        guard !when.isEmpty, !how.isEmpty else { return }
        kept.removeAll { !$0.isTaught && $0.how == how }
        kept.append(Lesson(when: when, how: how, isTaught: false, at: date))
        let learned = kept.filter { !$0.isTaught }.sorted { $0.at < $1.at }
        if learned.count > Self.learnedKept {
            let dropped = Set(learned.prefix(learned.count - Self.learnedKept).map(\.id))
            kept.removeAll { dropped.contains($0.id) }
        }
        store()
    }

    public func change(_ id: Lesson.ID, when: String, how: String) {
        let when = Self.trimmed(when), how = Self.trimmed(how)
        guard !when.isEmpty, !how.isEmpty, let index = kept.firstIndex(where: { $0.id == id }) else { return }
        (kept[index].when, kept[index].how, kept[index].isTaught, kept[index].at) = (when, how, true, .now)
        store()
    }

    public func forget(_ id: Lesson.ID) {
        kept.removeAll { $0.id == id }
        store()
    }

    public func forgetAll() {
        kept = []
        store()
    }

    func fitting(_ request: String) -> [Lesson] {
        kept.map { (likeness: RequestKind.likeness(request, $0.when), lesson: $0) }
            .filter { $0.likeness >= 2 }
            .sorted { ($0.likeness, $0.lesson.isTaught ? 1 : 0, $0.lesson.at) > ($1.likeness, $1.lesson.isTaught ? 1 : 0, $1.lesson.at) }
            .prefix(Self.shown).map(\.lesson)
    }

    static func written(_ lessons: [Lesson]) -> String {
        lessons.map { "\(Snapshot.quote($0.when, longest)): \($0.how)" + ($0.isTaught ? " (taught by the user)" : " (worked before)") }.joined(separator: "\n")
    }

    private static func trimmed(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        return line.cut(to: longest)
    }

    private func store() { OwnFile.write(kept, to: file) }
}
