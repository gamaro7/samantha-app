import Foundation
import SamanthaBrain

public struct MemoryNote: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public let from: Date
    public let to: Date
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
    private static let encoder: JSONEncoder = { let coder = JSONEncoder(); coder.dateEncodingStrategy = .iso8601; return coder }()
    private static let decoder: JSONDecoder = { let coder = JSONDecoder(); coder.dateDecodingStrategy = .iso8601; return coder }()

    public init(file: URL) {
        self.file = file
        kept = (try? Self.decoder.decode(Kept.self, from: Data(contentsOf: file))) ?? Kept()
    }

    public var notes: [MemoryNote] { kept.notes }
    var waiting: [Moment] { kept.waiting }
    public var hasWaiting: Bool { kept.waiting.contains { $0.kind == .you } }

    public func add(_ moment: Moment) {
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
        if !summary.isEmpty, summary.uppercased() != Self.nothing, let first = taken.first, let last = taken.last {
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
        let time = Date.FormatStyle(date: .abbreviated, time: .shortened)
        return moments.map { moment in
            let at = moment.at.formatted(time)
            return switch moment.kind {
            case .you: "\(at) The user: \(moment.text)"
            case .her: "\(at) \(moment.detail ?? name): \(moment.text)"
            case .did: "\(at) \(name) did: \(moment.text)"
            case .failed: "\(at) \(name) couldn't: \(moment.text). \(moment.detail ?? "")"
            case .question: "\(at) \(name) asked: \(moment.text) The user: \(moment.detail ?? "no answer")"
            }
        }
        .joined(separator: "\n")
    }

    static func summarizing(as name: String) -> String {
        """
        You keep the memory of \(name), a voice assistant on the user's Mac. Below is a stretch of conversation, with times. \
        Write one short note to remember it by: what the user told you about themselves, people, preferences and plans, \
        and what was asked and done, with app names. Mention anything left unfinished. Plain sentences, at most 60 words, \
        no list and no heading. Leave out greetings and small talk that says nothing about the user. \
        Never write passwords, codes or card numbers. If nothing is worth remembering, reply with the single word \(nothing).
        """
    }

    static func merging(as name: String) -> String {
        """
        You keep the memory of \(name), a voice assistant on the user's Mac. Merge these dated notes into one note of at most \
        90 words. Keep what the user told you about themselves, people, preferences and plans, and the important things done, \
        each with its date. Drop what a later note replaces. Plain sentences, no list and no heading.
        """
    }

    private static func ask(_ brain: any Brain, _ instructions: String, _ text: String) async throws -> (String, Usage) {
        var reply = "", usage = Usage()
        for try await event in brain.turn(TurnInput(instructions: instructions, text: text)) {
            switch event {
            case .text(let piece): reply += piece
            case .usage(let spent): usage = spent
            case .thinking: break
            }
        }
        return (reply.trimmingCharacters(in: .whitespacesAndNewlines), usage)
    }

    private func store() {
        let folder = file.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard let data = try? Self.encoder.encode(kept) else { return }
        try? data.write(to: file, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path(percentEncoded: false))
    }
}
