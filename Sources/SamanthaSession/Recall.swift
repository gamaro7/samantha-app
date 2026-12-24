import Foundation
import SamanthaBrain
import SamanthaCore

public struct MemoryNote: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    let from: Date
    let to: Date
    public let text: String

    public init(from: Date, to: Date, text: String) { (self.from, self.to, self.text) = (from, to, text) }
}

public actor Recall {
    public static let budget = 3_000
    static let waitingLimit = 80
    static let nothing = "NOTHING"

    private struct Kept: Codable {
        var notes: [MemoryNote] = []
        var waiting: [Moment] = []
    }

    private let file: URL
    private var kept: Kept
    private var isSettling = false

    public init(file: URL) {
        self.file = file
        kept = OwnFile.read(Kept.self, from: file) ?? Kept()
    }

    public var notes: [MemoryNote] { kept.notes }
    public var hasWaiting: Bool { kept.waiting.contains { $0.kind == .you } }

    public func add(_ moment: Moment) {
        guard moment.kind != .overheard else { return }
        kept.waiting.append(moment)
        if kept.waiting.count > Self.waitingLimit { kept.waiting.removeFirst(kept.waiting.count - Self.waitingLimit) }
        store()
    }

    public func settle(with brain: any Brain, as name: String) async throws -> [Usage] {
        guard !isSettling, hasWaiting else { return [] }
        isSettling = true
        defer { isSettling = false }
        let taken = kept.waiting
        let (summary, usage) = try await Self.ask(brain, Self.summarizing(as: name), Self.transcript(taken, as: name))
        var spent = [usage]
        let ids = Set(taken.map(\.id))
        kept.waiting.removeAll { ids.contains($0.id) }
        if !Self.isNothing(summary), let first = taken.first, let last = taken.last {
            kept.notes.append(MemoryNote(from: first.at, to: last.at, text: summary))
        }
        store()
        while kept.notes.count > 1, kept.notes.reduce(0, { $0 + $1.text.count }) > Self.budget {
            let oldest = Array(kept.notes.prefix(max(2, kept.notes.count / 2)))
            let (merged, usage) = try await Self.ask(brain, Self.merging(as: name), oldest.map { "\(Self.dated($0)): \($0.text)" }.joined(separator: "\n"))
            spent.append(usage)
            guard !merged.isEmpty, let first = oldest.first, let last = oldest.last else { break }
            let ids = Set(oldest.map(\.id))
            kept.notes.removeAll { ids.contains($0.id) }
            kept.notes.insert(MemoryNote(from: first.from, to: last.to, text: merged), at: 0)
            store()
        }
        return spent
    }

    public func forget(_ id: MemoryNote.ID) {
        kept.notes.removeAll { $0.id == id }
        store()
    }

    public func forgetAll() {
        kept = Kept()
        store()
    }

    public var remembered: String {
        guard !kept.notes.isEmpty else { return "" }
        return "Notes you kept from earlier conversations, oldest first. Use them when they help, and don't read them out.\n"
            + kept.notes.map { "- \(Self.dated($0)): \($0.text)" }.joined(separator: "\n")
    }

    public static func dated(_ note: MemoryNote) -> String {
        let day = Date.FormatStyle(date: .abbreviated, time: .omitted)
        let from = note.from.formatted(day), to = note.to.formatted(day)
        return from == to ? from : "\(from) to \(to)"
    }

    static func transcript(_ moments: [Moment], as name: String) -> String {
        moments.map { moment in
            let at = LocalTime.short(moment.at)
            return switch moment.kind {
            case .you: "\(at) The user: \(moment.text)"
            case .overheard: "\(at) Overheard, not meant for \(name): \(moment.text)"
            case .reply: "\(at) \(moment.by ?? name): \(moment.text)"
            case .did: "\(at) \(moment.by ?? name) did: \(moment.text)"
            case .failed: "\(at) \(moment.by ?? name) couldn't: \(moment.text). \(moment.detail ?? "")"
            case .question: "\(at) \(moment.by ?? name) asked: \(moment.text) The user: \(moment.detail ?? "no answer")"
            }
        }
        .joined(separator: "\n")
    }

    static func isNothing(_ summary: String) -> Bool {
        summary.split(whereSeparator: { !$0.isLetter }).first.map { $0.uppercased() == nothing } ?? true
    }

    static func summarizing(as name: String) -> String {
        """
        You keep the memory of \(name), a voice assistant on the user's Mac. Below is a stretch of conversation, with times. \
        Write one short note to remember it by: what the user told you about themselves, people, preferences and plans, \
        and what was asked and done, with app names. Mention anything left unfinished, and what stopped it in the world, like a shop \
        that was closed or an app that isn't set up. Leave out problems in how you worked, like a click that was blocked or a control \
        you couldn't find, because those get fixed. Plain English sentences, at most 60 words, \
        no list and no heading. Leave out greetings and small talk that says nothing about the user. \
        Never write passwords, codes or card numbers. If nothing is worth remembering, reply with the single word \(nothing). A note never begins with that word.
        """
    }

    static func merging(as name: String) -> String {
        """
        You keep the memory of \(name), a voice assistant on the user's Mac. Merge these dated notes into one note of at most \
        90 words. Keep what the user told you about themselves, people, preferences and plans, and the important things done, \
        each with its date. Drop what a later note replaces, and problems in how you worked. Plain English sentences, no list and no heading.
        """
    }

    private static func ask(_ brain: any Brain, _ instructions: String, _ text: String) async throws -> (String, Usage) {
        var reply = "", usage = Usage()
        for try await event in brain.turn(TurnInput(instructions: instructions, text: text)) {
            switch event {
            case .text(let piece): reply += piece
            case .usage(let spent): usage = spent
            case .thinking, .refused: break
            }
        }
        return (reply.trimmingCharacters(in: .whitespacesAndNewlines), usage)
    }

    private func store() { OwnFile.write(kept, to: file) }
}
