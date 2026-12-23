import Foundation

public enum HelperWire {
    public static func line(_ value: some Encodable) -> Data? {
        guard var line = try? JSONEncoder().encode(value) else { return nil }
        line.append(0x0A)
        return line
    }

    public struct Room: Codable, Equatable, Sendable {
        public let room: String
        public let key: String
        public init(room: String, key: Data) { (self.room, self.key) = (room, key.base64EncodedString()) }
    }

    public struct Message: Codable, Equatable, Sendable {
        public static let picture: UInt8 = 1, voice: UInt8 = 2
        public let link: String
        public var text: String?
        public var kind: UInt8?
        public var data: String?
        public init(link: String, text: String? = nil, kind: UInt8? = nil, data: Data? = nil) { (self.link, self.text, self.kind, self.data) = (link, text, kind, data?.base64EncodedString()) }
    }

    public struct Command: Codable, Equatable, Sendable {
        public var load: String?
        public var listen: [Room]?
        public var send: Message?
        public var trust: String?
        public var close: String?
        public var status: Bool?
        public var hear: Hearing?
        public init(
            load: String? = nil, listen: [Room]? = nil, send: Message? = nil, trust: String? = nil, close: String? = nil, status: Bool? = nil, hear: Hearing? = nil
        ) {
            (self.load, self.listen, self.send, self.trust, self.close, self.status, self.hear) = (load, listen, send, trust, close, status, hear)
        }
    }

    public struct Hearing: Codable, Equatable, Sendable {
        public let link: String, on: Bool
        public init(link: String, on: Bool) { (self.link, self.on) = (link, on) }
    }

    public struct Sound: Codable, Equatable, Sendable {
        public let link: String, rate: Int, data: String
        public init(link: String, rate: Int, data: String) { (self.link, self.rate, self.data) = (link, rate, data) }

        public var samples: [Float] {
            guard let bytes = Data(base64Encoded: data) else { return [] }
            return stride(from: 0, to: bytes.count - 1, by: 2).map { Float(Int16(bitPattern: UInt16(bytes[$0]) | UInt16(bytes[$0 + 1]) << 8)) / 32_768 }
        }
    }

    public struct Opened: Codable, Equatable, Sendable {
        public let link: String, room: String
        public init(link: String, room: String) { (self.link, self.room) = (link, room) }
    }

    public struct Link: Codable, Equatable, Sendable {
        public let link: String
        public init(link: String) { self.link = link }
    }

    public struct Status: Codable, Equatable, Sendable { public let services: Int, refused: Int }

    public struct Event: Codable, Equatable, Sendable {
        public var ready: Bool?
        public var listening: [String]?
        public var open: Opened?
        public var heard: Message?
        public var bytes: Message?
        public var closed: Link?
        public var status: Status?
        public var sound: Sound?
        public var quit: Bool?
        public init(
            ready: Bool? = nil, listening: [String]? = nil, open: Opened? = nil, heard: Message? = nil, bytes: Message? = nil, closed: Link? = nil, status: Status? = nil, sound: Sound? = nil,
            quit: Bool? = nil
        ) {
            (self.ready, self.listening, self.open, self.heard, self.bytes, self.closed, self.status, self.sound, self.quit) =
                (ready, listening, open, heard, bytes, closed, status, sound, quit)
        }
    }
}

public struct Relay: Sendable {
    public static let strangerLimit = 4_096, signedInLimit = 65_536, strangers = 4
    public static let signInTime: TimeInterval = 10

    public enum Verdict: Equatable, Sendable { case pass, drop, close }

    private var links: [String: (opened: Date, trusted: Bool)] = [:]

    public init() {}

    public mutating func check(_ event: HelperWire.Event, now: Date = .now) -> Verdict {
        guard event.quit == nil else { return .drop }
        if let open = event.open {
            guard links.values.filter({ !$0.trusted }).count < Self.strangers else { return .close }
            links[open.link] = (now, false)
            return .pass
        }
        if let closed = event.closed { return links.removeValue(forKey: closed.link) == nil ? .drop : .pass }
        if let heard = event.heard {
            guard let link = links[heard.link], let text = heard.text else { return .drop }
            return text.utf8.count <= (link.trusted ? Self.signedInLimit : Self.strangerLimit) ? .pass : .close
        }
        if let bytes = event.bytes { return links[bytes.link] == nil ? .drop : .close }
        if let sound = event.sound { return links[sound.link]?.trusted == true ? .pass : .drop }
        return .pass
    }

    public mutating func trust(_ link: String) { links[link]?.trusted = true }

    public func overdue(now: Date = .now) -> [String] {
        links.filter { !$0.value.trusted && now.timeIntervalSince($0.value.opened) >= Self.signInTime }.map(\.key).sorted()
    }

    public func link(_ event: HelperWire.Event) -> String? { event.open?.link ?? event.heard?.link ?? event.bytes?.link ?? event.closed?.link ?? event.sound?.link }
}
