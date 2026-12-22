import CryptoKit
import Foundation
import SamanthaCore

public struct PhoneMessage: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case pair, open, ask, answer, stop, skip, screen, signOut, remoteOff, forget, setting, edit, talk, played
        case hello, offered, paired, declined, signedIn, signedOut, state, said, question, devices, problem, settings, hold, silence
    }

    public var type: Kind
    public var text: String?
    public var detail: String?
    public var choices: [String]?
    public var name: String?
    public var id: String?
    public var yes: Bool?
    public var on: Bool?
    public var faceID: Bool?
    public var version: String?
    public var challenge: String?
    public var passkey: String?
    public var clientData: String?
    public var attestation: String?
    public var authenticatorData: String?
    public var signature: String?
    public var link: String?
    public var devices: [Device]?
    public var settings: [PhoneSetting]?
    public var fields: [String: String]?

    public struct Device: Codable, Equatable, Sendable {
        public let id: String, name: String, lastUsed: Date, here: Bool
    }

    public init(_ type: Kind, text: String? = nil, name: String? = nil, id: String? = nil, yes: Bool? = nil, on: Bool? = nil, faceID: Bool? = nil, version: String? = nil, challenge: String? = nil) {
        (self.type, self.text, self.name, self.id, self.yes, self.on, self.faceID, self.version, self.challenge) = (type, text, name, id, yes, on, faceID, version, challenge)
    }

    public var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: (try? encoder.encode(self)) ?? Data(), as: UTF8.self)
    }

    var answer: (passkey: Data, clientData: Data, authenticatorData: Data, signature: Data)? {
        guard let passkey = passkey.flatMap(Data.init(base64URL:)), let clientData = clientData.flatMap(Data.init(base64URL:)),
            let authenticatorData = authenticatorData.flatMap(Data.init(base64URL:)), let signature = signature.flatMap(Data.init(base64URL:))
        else { return nil }
        return (passkey, clientData, authenticatorData, signature)
    }
}

public struct Visits: Sendable {
    public enum Effect: Equatable, Sendable {
        case send(String, PhoneMessage)
        case picture(String, Data)
        case voice(String, Data)
        case close(String)
        case trust(String)
        case rooms
        case save
        case offered(SignIn.Pending)
        case paired(PairedDevice)
        case visit(UUID)
        case left(UUID)
        case ask(String)
        case answer(String, yes: Bool, faceID: Bool)
        case stop, skip, remoteOff
        case screen(Bool)
        case setting(String, String)
        case edit(String, [String: String])
        case talk(Bool)
        case hear(String, Bool)
        case sound(rate: Int, [Float])
        case tookCharge
        case played(Int)
    }

    public static let invitationRoom = "invitation"

    public private(set) var signIn: SignIn
    public private(set) var visitor: UUID?
    public private(set) var isInCharge = false
    private var links: [String: String] = [:]
    private var visit: String?
    private var questions: [String: Data] = [:]
    private var invitation: SignIn.Invitation?
    private let version: String, mac: String

    public init(signIn: SignIn, version: String, mac: String) { (self.signIn, self.version, self.mac) = (signIn, version, mac) }

    public mutating func invite(now: Date = .now) -> Data {
        let made = signIn.invite(now: now)
        invitation = made
        return made.secret
    }

    package func rooms(sealer: Sealer, now: Date = .now) -> [HelperWire.Room] {
        let devices = signIn.devices.compactMap { device in signIn.link(of: device.id, sealer: sealer).map { HelperWire.Room(room: device.id.uuidString, key: $0) } }
        guard let invitation, now < invitation.expires else { return devices }
        return [HelperWire.Room(room: Self.invitationRoom, key: invitation.secret)] + devices
    }

    public mutating func received(_ event: HelperWire.Event, now: Date = .now) -> [Effect] {
        if let open = event.open { return opened(open.link, room: open.room) }
        if let message = event.heard, let text = message.text { return heard(message.link, text, now: now) }
        if let gone = event.closed { return closed(gone.link) }
        if let sound = event.sound, sound.link == visit { return [.sound(rate: sound.rate, sound.samples)] }
        return []
    }

    package func command(for effect: Effect, sealer: Sealer) -> HelperWire.Command? {
        switch effect {
        case .send(let link, let message): .init(send: .init(link: link, text: message.json))
        case .picture(let link, let jpeg): .init(send: .init(link: link, kind: HelperWire.Message.picture, data: jpeg))
        case .voice(let link, let piece): .init(send: .init(link: link, kind: HelperWire.Message.voice, data: piece))
        case .close(let link): .init(close: link)
        case .trust(let link): .init(trust: link)
        case .hear(let link, let on): .init(hear: .init(link: link, on: on))
        case .rooms: .init(listen: rooms(sealer: sealer))
        default: nil
        }
    }

    public mutating func opened(_ link: String, room: String) -> [Effect] {
        links[link] = room
        return [.send(link, .init(.hello, name: mac, version: version))]
    }

    public mutating func closed(_ link: String) -> [Effect] {
        links[link] = nil
        guard link == visit, let device = visitor else { return [] }
        (visit, visitor, isInCharge) = (nil, nil, false)
        return [.left(device)]
    }

    public mutating func heard(_ link: String, _ text: String, now: Date = .now) -> [Effect] {
        guard let room = links[link], let message = try? JSONDecoder().decode(PhoneMessage.self, from: Data(text.utf8)) else { return [.close(link)] }
        if room == Self.invitationRoom { return pairing(link, message, now: now) }
        guard let device = UUID(uuidString: room) else { return [.close(link)] }
        if message.type == .open { return open(link, device, message, now: now) }
        guard link == visit else { return [.close(link)] }
        if message.type == .played { return message.id.flatMap(Int.init).map { [.played($0)] } ?? [] }
        guard (try? signIn.used(device, now: now)) != nil else { return [.close(link)] }
        let takesCharge = !isInCharge && (message.type == .talk ? message.on == true : [.ask, .setting, .edit].contains(message.type))
        isInCharge = isInCharge || takesCharge
        return (takesCharge ? [.tookCharge] : []) + request(link, device, message, now: now)
    }

    private mutating func request(_ link: String, _ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        switch message.type {
        case .ask: return message.text.map { [.ask(String($0.prefix(2_000)))] } ?? []
        case .answer: return answer(link, device, message, now: now)
        case .stop: return [.stop]
        case .skip: return [.skip]
        case .screen: return [.screen(message.on == true)]
        case .signOut:
            signIn.signOut(device)
            return [.close(link)] + closed(link)
        case .remoteOff: return [.remoteOff]
        case .setting:
            guard let name = message.name, let wanted = message.text else { return [] }
            return [.setting(String(name.prefix(200)), String(wanted.prefix(200)))]
        case .talk: return [.hear(link, message.on == true), .talk(message.on == true)]
        case .edit:
            guard let name = message.name, let fields = message.fields, (1...10).contains(fields.count) else { return [] }
            return [.edit(String(name.prefix(200)), fields.mapValues { String($0.prefix(PhoneSetting.longest + 1)) })]
        case .forget:
            guard let id = message.id.flatMap(UUID.init(uuidString:)) else { return [] }
            return forget(id)
        default: return []
        }
    }

    package mutating func pair(sealer: Sealer, now: Date = .now) -> [Effect] {
        guard let device = try? signIn.pair(sealer: sealer, now: now) else { return [] }
        invitation = nil
        let invited = links.filter { $0.value == Self.invitationRoom }.map(\.key).sorted()
        return invited.map { .send($0, .init(.paired)) } + [.save, .rooms, .paired(device)]
    }

    public mutating func decline() -> [Effect] {
        signIn.decline()
        invitation = nil
        let invited = links.filter { $0.value == Self.invitationRoom }.map(\.key).sorted()
        return invited.flatMap { [.send($0, .init(.declined)), .close($0)] } + [.rooms]
    }

    public mutating func forget(_ device: UUID) -> [Effect] {
        signIn.forget(device)
        var effects: [Effect] = [.save, .rooms]
        if visitor == device, let link = visit {
            effects += [.send(link, .init(.signedOut, text: "This phone was forgotten.")), .close(link)] + closed(link)
        }
        return effects
    }

    public mutating func disconnect() -> [Effect] {
        guard let link = visit, let device = visitor else { return [] }
        signIn.signOut(device)
        return [.send(link, .init(.signedOut, text: "Disconnected at the Mac.")), .close(link)] + closed(link)
    }

    public mutating func tick(now: Date = .now) -> [Effect] {
        guard let link = visit, let device = visitor, !signIn.isSignedIn(device, now: now) else { return [] }
        return [.send(link, .init(.signedOut, text: "Signed out after 10 minutes without use.")), .close(link)] + closed(link)
    }

    public mutating func ask(_ question: String, detail: String? = nil, choices: (no: String, yes: String) = ("No", "Yes"), about step: Data, faceID: Bool, now: Date = .now) -> [Effect] {
        guard let link = visit, let device = visitor else { return [] }
        let id = UUID().uuidString
        questions[id] = step
        let challenge = faceID ? signIn.challenge(forStep: step, of: device, now: now).base64URL : nil
        var message = PhoneMessage(.question, text: question, id: id, faceID: faceID, challenge: challenge)
        (message.detail, message.choices) = (detail, [choices.no, choices.yes])
        return [.send(link, message)]
    }

    public func tell(_ message: PhoneMessage) -> [Effect] { visit.map { [.send($0, message)] } ?? [] }

    public var phones: PhoneMessage {
        var message = PhoneMessage(.devices)
        message.devices = signIn.devices.map { .init(id: $0.id.uuidString, name: $0.name, lastUsed: $0.lastUsed, here: $0.id == visitor) }
        return message
    }

    public func show(_ picture: Data) -> [Effect] { visit.map { [.picture($0, picture)] } ?? [] }

    public func voice(_ id: Int, _ piece: Data) -> [Effect] { visit.map { [.voice($0, withUnsafeBytes(of: UInt32(truncatingIfNeeded: id).bigEndian) { Data($0) } + piece)] } ?? [] }

    private mutating func pairing(_ link: String, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard message.type == .pair, let clientData = message.clientData.flatMap(Data.init(base64URL:)), let attestation = message.attestation.flatMap(Data.init(base64URL:)),
            let key = message.link.flatMap(Data.init(base64URL:)), let pending = try? signIn.offer(clientData: clientData, attestation: attestation, link: key, name: message.name ?? "", now: now)
        else { return [.send(link, .init(.problem, text: "This pairing code didn’t work. Make a new one at the Mac.")), .close(link)] }
        return [.send(link, .init(.offered)), .offered(pending)]
    }

    private mutating func open(_ link: String, _ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard let answer = message.answer,
            (try? signIn.signIn(device, passkey: answer.passkey, clientData: answer.clientData, authenticatorData: answer.authenticatorData, signature: answer.signature, now: now)) != nil
        else { return [.send(link, .init(.problem, text: "Your phone couldn’t be checked. Try again.")), .close(link)] }
        var effects: [Effect] = [.trust(link), .save]
        if let previous = visit, previous != link {
            effects += [.send(previous, .init(.signedOut, text: "Another phone signed in.")), .close(previous)] + closed(previous)
        }
        (visit, visitor) = (link, device)
        return effects + [.send(link, .init(.signedIn, name: signIn.devices.first { $0.id == device }?.name)), .visit(device)]
    }

    private mutating func answer(_ link: String, _ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard let id = message.id, let step = questions.removeValue(forKey: id) else { return [] }
        let yes = message.yes == true
        guard yes, let signed = message.answer else { return [.answer(id, yes: yes, faceID: false)] }
        let checked = (try? signIn.approve(step, by: device, passkey: signed.passkey, clientData: signed.clientData, authenticatorData: signed.authenticatorData, signature: signed.signature, now: now)) != nil
        return [.answer(id, yes: checked, faceID: checked)]
    }
}
