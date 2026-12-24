import CryptoKit
import Foundation

public struct SideDoor: Sendable {
    public struct Invitation: Equatable, Sendable {
        public let user: String, pass: String
    }

    public enum Effect: Equatable, Sendable { case send(Data), forward(Data, port: UInt16), close }

    public static let life: TimeInterval = 20, signInTime: TimeInterval = 5, silence: TimeInterval = 40
    public static let strangers = 8, uses = 4
    static let largest = 2_048, realm = "samantha", stay: UInt32 = 600, unused: UInt16 = 49_151

    private struct Guest: Sendable {
        let key: Data
        var until: Date, entries: [Data: Int] = [:], ports: Set<UInt16> = []
    }

    private struct Caller: Sendable {
        let came: Date
        var heard: Date
        var user: String? = nil
        var rest = Data(), channels: [UInt16: UInt16] = [:]
    }

    public var hosts: [String]
    private let nonce = Data((0..<8).map { _ in UInt8.random(in: 0...255) }).base64EncodedString()
    private var guests: [String: Guest] = [:], callers: [Int: Caller] = [:], number = 0

    public init(hosts: [String]) { self.hosts = hosts }

    static func key(_ user: String, _ pass: String) -> Data { Data(Insecure.MD5.hash(data: Data("\(user):\(realm):\(pass)".utf8))) }

    static func framed(_ data: Data, channel: UInt16) -> Data { channel.bytes + UInt16(data.count).bytes + data + Data(count: Stun.padding(data.count)) }

    public func isOpen(now: Date) -> Bool { guests.values.contains { now < $0.until } }

    public mutating func invite(now: Date) -> Invitation {
        let inside = Set(callers.values.compactMap(\.user))
        guests = guests.filter { now < $0.value.until || inside.contains($0.key) }
        let invitation = Invitation(user: Self.secret(12), pass: Self.secret(32))
        guests[invitation.user] = Guest(key: Self.key(invitation.user, invitation.pass), until: now + Self.life)
        return invitation
    }

    public mutating func allow(_ user: String, ports: Set<UInt16>) { guests[user]?.ports = ports }

    public mutating func shut(_ user: String, now: Date) { guests[user]?.until = now }

    public mutating func came(now: Date) -> Int? {
        guard isOpen(now: now), callers.values.count(where: { $0.user == nil }) < Self.strangers else { return nil }
        number += 1
        callers[number] = Caller(came: now, heard: now)
        return number
    }

    public mutating func left(_ id: Int) { callers[id] = nil }

    public func overdue(now: Date) -> [Int] {
        callers.filter { now.timeIntervalSince($0.value.heard) >= Self.silence || $0.value.user == nil && now.timeIntervalSince($0.value.came) >= Self.signInTime }.map(\.key).sorted()
    }

    public mutating func received(_ data: Data, from id: Int, now: Date) -> [Effect] {
        guard var caller = callers[id] else { return [.close] }
        (caller.heard, caller.rest) = (now, caller.rest + data)
        var effects: [Effect] = []
        while caller.rest.count >= 4 {
            let isFrame = caller.rest[caller.rest.startIndex] >= 0x40, size = caller.rest.number(at: 2)
            let whole = isFrame ? 4 + size + Stun.padding(size) : Stun.head + size
            guard whole <= Self.largest, !isFrame || caller.user != nil else { return end(id, effects) }
            guard caller.rest.count >= whole else { break }
            let part = Data(caller.rest.prefix(whole))
            caller.rest = Data(caller.rest.dropFirst(whole))
            if isFrame {
                if let port = caller.channels[UInt16(part.number(at: 0))] { effects.append(.forward(part[4..<(4 + size)], port: port)) }
                continue
            }
            guard let message = Stun(part) else { return end(id, effects) }
            effects += answer(message, &caller, id, now: now)
            if effects.last == .close { return end(id, Array(effects.dropLast())) }
        }
        callers[id] = caller
        return effects
    }

    public func wrapped(_ data: Data, from port: UInt16, to id: Int) -> Data? {
        guard let caller = callers[id], let user = caller.user, guests[user]?.ports.contains(port) == true, data.count <= Self.largest, let host = hosts.first else { return nil }
        if let channel = caller.channels.first(where: { $0.value == port })?.key { return Self.framed(data, channel: channel) }
        return Stun(kind: Stun.Kind.data.note, id: Data((0..<12).map { _ in UInt8.random(in: 0...255) }), attributes: [.peer(host, port), .content(data)]).data(key: nil)
    }

    private mutating func end(_ id: Int, _ effects: [Effect]) -> [Effect] {
        callers[id] = nil
        return effects + [.close]
    }

    private mutating func answer(_ message: Stun, _ caller: inout Caller, _ id: Int, now: Date) -> [Effect] {
        if message.kind == Stun.Kind.send.note {
            guard let port = port(message, of: caller), let content = message[Stun.Attribute.contentType] else { return [] }
            return [.forward(content, port: port)]
        }
        guard let kind = Stun.Kind(rawValue: message.kind), kind != .send, kind != .data else { return [.close] }
        func reply(_ attributes: [Stun.Attribute], error: Int? = nil, key: Data?) -> Effect {
            .send(Stun(kind: error == nil ? kind.success : kind.failure, id: message.id, attributes: (error.map { [.error($0)] } ?? []) + attributes).data(key: key))
        }
        let refusal = reply([.realm(Self.realm), .nonce(nonce)], error: 401, key: nil)
        guard let user = message.user else { return [refusal] }
        guard let guest = guests[user], message.isSigned(with: guest.key), caller.user == nil || caller.user == user else { return [refusal, .close] }
        if kind == .allocate {
            let entry = guest.entries[message.id], isNew = entry == nil && caller.user == nil && now < guest.until && guest.entries.count < Self.uses
            guard isNew || entry == id, let host = hosts.first else { return [refusal, .close] }
            guests[user]?.entries[message.id] = id
            caller.user = user
            return [reply([.address(Stun.Attribute.relayedType, host, Self.unused), .address(Stun.Attribute.mappedType, host, Self.unused), .life(Self.stay)], key: guest.key)]
        }
        guard caller.user == user else { return [refusal, .close] }
        switch kind {
        case .refresh:
            let isLeaving = message.life == 0
            return [reply([.life(isLeaving ? 0 : Self.stay)], key: guest.key)] + (isLeaving ? [.close] : [])
        case .bind:
            guard let port = port(message, of: caller), let channel = message.channel, (0x4000..<0x8000).contains(channel) else { return [reply([], error: 403, key: guest.key)] }
            caller.channels = caller.channels.filter { $0.value != port }
            caller.channels[channel] = port
            return [reply([], key: guest.key)]
        case .permit:
            guard port(message, of: caller, anyPort: true) != nil else { return [reply([], error: 403, key: guest.key)] }
            return [reply([], key: guest.key)]
        case .allocate, .send, .data: return [.close]
        }
    }

    private func port(_ message: Stun, of caller: Caller, anyPort: Bool = false) -> UInt16? {
        guard let user = caller.user, let peer = message.peer, hosts.contains(peer.host), anyPort || guests[user]?.ports.contains(peer.port) == true else { return nil }
        return peer.port
    }

    private static func secret(_ count: Int) -> String {
        var random = SystemRandomNumberGenerator()
        return Data((0..<count).map { _ in UInt8.random(in: 0...255, using: &random) }).map { String(format: "%02x", $0) }.joined()
    }
}
