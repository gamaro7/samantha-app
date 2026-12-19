import Foundation
import SamanthaCore

public struct WatchScreen: Codable, Hashable, Sendable {
    public var title: String
    public var texts: [String]
    public var buttons: [String]
    public var isBusy: Bool

    public init(title: String = "", texts: [String] = [], buttons: [String] = [], isBusy: Bool = false) {
        (self.title, self.texts, self.buttons, self.isBusy) = (title, texts, buttons, isBusy)
    }
}

public enum WatchState: Codable, Hashable, Sendable {
    case shown(WatchScreen)
    case busy
    case closed
    case quit
}

public enum WatchRead: Sendable {
    case shown(WatchLook)
    case busy
    case closed
    case quit

    public init(_ state: WatchState, words: [String]) {
        switch state {
        case .shown(let screen): self = .shown(WatchLook(screen, words: words))
        case .busy: self = .busy
        case .closed: self = .closed
        case .quit: self = .quit
        }
    }

    public var look: WatchLook? { if case .shown(let look) = self { look } else { nil } }
}

public struct WatchLook: Sendable {
    public struct Player: Equatable, Sendable {
        public var isAd = false, hasReplay = false, isPaused = false
        public var at: Int?, length: Int?

        public var isAtEnd: Bool {
            guard let at, let length else { return false }
            return length > 0 && at >= length
        }
    }

    public let fingerprint: Int
    public let title: String
    public let isWorking: Bool
    public let question: String?
    public let player: Player
    public let mentions: Int

    public init(_ screen: WatchScreen, words: [String] = []) {
        fingerprint = screen.hashValue
        title = screen.title
        isWorking = Self.isWorking(screen)
        question = Self.question(in: screen)
        player = Self.player(in: screen)
        mentions = Self.count(words, in: screen.texts)
    }

    static let stops = Assistant.stopButtons.union(["cancel"])
    static let approvals: Set<String> = ["approve", "allow", "allow once", "always allow", "yes", "run", "run command", "accept", "confirm", "continue", "proceed"]
    static let refusals: Set<String> = ["deny", "reject", "no", "don't allow", "don’t allow", "decline", "cancel"]

    static func plain(_ text: String) -> String { text.lowercased().trimmingCharacters(in: .whitespaces) }

    static func isWorking(_ screen: WatchScreen) -> Bool {
        screen.isBusy || screen.buttons.contains { stops.contains(plain($0)) } || screen.texts.suffix(15).contains(where: interrupts)
            || screen.texts.suffix(3).contains(where: isStatus)
    }

    static func interrupts(_ line: String) -> Bool {
        (has(line, "to interrupt") || has(line, "to cancel") || has(line, "to stop")) && Assistant.isWorking([line])
    }

    static func has(_ text: String, _ part: String) -> Bool {
        var (text, part) = (text, part)
        return text.withUTF8 { whole in part.withUTF8 { piece in memmem(whole.baseAddress, whole.count, piece.baseAddress, piece.count) != nil } }
    }

    static func isStatus(_ text: String) -> Bool {
        guard text.utf8.count <= 180, has(text, "…") || has(text, "..."), text.count <= 60 else { return false }
        guard let first = text.split(whereSeparator: { !$0.isLetter }).first else { return false }
        return first.count > 4 && first.lowercased().hasSuffix("ing")
    }

    static func question(in screen: WatchScreen) -> String? {
        let labels = screen.buttons.count < 2 ? [] : Set(screen.buttons.map(plain))
        let lines = screen.texts.suffix(8).filter { $0.utf8.count <= 120 && (has($0, "1.") || has($0, "2.") || has($0, "/")) && $0.count <= 40 }.map(plain)
        let hasButtons = !labels.isDisjoint(with: approvals) && !labels.isDisjoint(with: refusals)
        let hasChoices = lines.contains { $0.hasSuffix("1. yes") } && lines.contains { $0.hasPrefix("2.") }
            || lines.contains { $0.contains("(y/n)") || $0.contains("[y/n]") }
        guard hasButtons || hasChoices else { return nil }
        return screen.texts.last { $0.contains("?") } ?? "a question"
    }

    static func player(in screen: WatchScreen) -> Player {
        var player = Player()
        for label in screen.buttons.map(plain) {
            if label.hasPrefix("replay") || label == "watch again" { player.hasReplay = true }
            if label == "play" || label.hasPrefix("play (") { player.isPaused = true }
            if label.hasPrefix("skip ad") { player.isAd = true }
        }
        let short = screen.texts.filter { $0.utf8.count <= 60 && $0.count <= 40 }
        for (index, text) in short.enumerated() {
            let line = plain(text)
            if line == "ad" || line.hasPrefix("ad ·") || line.hasPrefix("ad 1 of") || line.hasPrefix("ad 2 of") || line.contains("after ad") || line == "sponsored" {
                player.isAd = true
            }
            guard player.at == nil else { continue }
            let joined = index + 2 < short.count && plain(short[index + 1]) == "/" ? "\(text) / \(short[index + 2])" : text
            if let clock = clock(joined) { (player.at, player.length) = (clock.at, clock.length) }
        }
        return player
    }

    static func clock(_ text: String) -> (at: Int, length: Int)? {
        let halves = text.split(separator: "/")
        guard halves.count == 2, let at = seconds(halves[0]), let length = seconds(halves[1]) else { return nil }
        return (at, length)
    }

    private static func seconds(_ text: Substring) -> Int? {
        let parts = text.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        return parts.reduce(0) { $0 * 60 + (Int($1) ?? 0) }
    }

    static func count(_ words: [String], in texts: [String]) -> Int {
        guard !words.isEmpty else { return 0 }
        return texts.reduce(0) { total, text in
            let found = Words.normalized(text)
            guard found.count >= words.count else { return total }
            return total + (0...(found.count - words.count)).filter { found[$0..<$0 + words.count].elementsEqual(words) }.count
        }
    }
}
