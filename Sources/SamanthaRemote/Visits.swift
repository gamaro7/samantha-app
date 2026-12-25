import CryptoKit
import Foundation
import SamanthaCore

public struct PhoneMessage: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case pair, open, resume, ask, answer, stop, screen, signOut, remoteOff, forget, setting, edit, talk, played
        case hello, offered, paired, declined, signedIn, resumed, signedOut, state, said, question, answered, devices, problem, settings, hold, silence, locked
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
    public var token: String?
    public var number: Int?
    public var last: Int?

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
        case failed(String)
        case visit(UUID)
        case left(UUID)
        case ask(String)
        case answer(String, yes: Bool, faceID: Bool)
        case unlock(Bool)
        case shutOut
        case leftCharge
        case stop, remoteOff
        case screen(Bool)
        case setting(String, String)
        case edit(String, [String: String])
        case talk(Bool)
        case hear(String, Bool)
        case sound(rate: Int, [Float])
        case tookCharge
        case played(Int)
        case unheard
    }

    public static let invitationRoom = "invitation"
    public static let awayLimit: TimeInterval = 60
    static let keptBytes = 16_000_000, keptLines = 200

    public private(set) var signIn: SignIn
    public var notReady: String?
    private var current: Visit?
    private var links: [String: String] = [:]
    private var invitation: SignIn.Invitation?
    private var missed: [UUID: [PhoneMessage]] = [:]
    private let version: String, mac: String

    public var visitor: UUID? { current?.device }
    public var awaitsPicture: Bool { current.map { $0.link != nil && !$0.isPictureOnItsWay } ?? false }
    public var isInCharge: Bool { current?.isInCharge == true }

    private enum Posted: Sendable {
        case text(PhoneMessage), picture(Data), voice(Data)

        func effect(_ link: String) -> Effect {
            switch self {
            case .text(let message): .send(link, message)
            case .picture(let jpeg): .picture(link, jpeg)
            case .voice(let piece): .voice(link, piece)
            }
        }

        var size: Int {
            switch self {
            case .text(let message): message.json.utf8.count
            case .picture(let data), .voice(let data): data.count
            }
        }

        var isPicture: Bool { if case .picture = self { true } else { false } }
    }

    private struct Visit: Sendable {
        let device: UUID
        var link: String?
        var away: Date?
        var token = SignIn.random(), lastToken: Data?
        var isInCharge = false, isTalking = false, isShutOut = false, isPictureOnItsWay = false, hasLeft = false
        var worked = Date.distantPast
        var lines: [PhoneMessage] = []
        var lastPicture: Data?
        var questions: [String: Data] = [:], unlocks: [String: Data] = [:]
        var posted = 0, heard = 0, forgotten = 0, kept = 0
        var outbox: [(number: Int, item: Posted)] = []

        mutating func post(_ make: (Int) -> Posted) -> [Effect] {
            guard !hasLeft else { return [] }
            posted += 1
            let item = make(posted)
            if item.isPicture {
                kept -= outbox.filter { $0.item.isPicture }.reduce(0) { $0 + $1.item.size }
                outbox.removeAll { $0.item.isPicture }
            }
            outbox.append((posted, item))
            kept += item.size
            while kept > Visits.keptBytes, outbox.count > 1 {
                let old = outbox.removeFirst()
                (kept, forgotten) = (kept - old.item.size, old.number)
            }
            return link.map { [item.effect($0)] } ?? []
        }

        mutating func leave() { (hasLeft, outbox, kept, forgotten) = (true, [], 0, posted) }
    }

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
        if let gone = event.closed { return closed(gone.link, now: now) }
        if let sound = event.sound, let visit = current, visit.isTalking, sound.link == visit.link { return [.sound(rate: sound.rate, sound.samples)] }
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

    public mutating func closed(_ link: String, now: Date = .now) -> [Effect] {
        links[link] = nil
        guard current?.link == link else { return [] }
        return away(now: now)
    }

    private mutating func away(now: Date) -> [Effect] {
        guard var visit = current else { return [] }
        let talk: [Effect] = visit.isTalking ? [.talk(false)] : []
        (visit.link, visit.away, visit.isTalking) = (nil, now, false)
        current = visit
        return talk
    }

    public mutating func heard(_ link: String, _ text: String, now: Date = .now) -> [Effect] {
        guard let room = links[link], let message = try? JSONDecoder().decode(PhoneMessage.self, from: Data(text.utf8)) else { return [.close(link)] }
        if room == Self.invitationRoom { return pairing(link, message, now: now) }
        guard let device = UUID(uuidString: room) else { return [.close(link)] }
        if message.type == .open { return open(link, device, message, now: now) }
        if message.type == .resume { return resume(link, device, message, now: now) }
        guard let visit = current, visit.link == link else { return [.close(link)] }
        guard let number = message.number, number > visit.heard else { return [] }
        current?.heard = number
        current?.lastToken = nil
        if message.type == .played {
            if message.id == "picture" { current?.isPictureOnItsWay = false }
            return message.id.flatMap(Int.init).map { [.played($0)] } ?? []
        }
        guard (try? signIn.used(device, now: now)) != nil else { return end() }
        let commands = message.type == .talk ? message.on == true : message.type == .ask
        if commands, let notReady { return tell(.init(.said, text: notReady, name: "step")) }
        if commands, current?.isShutOut == true { return [.shutOut] }
        if message.type == .talk { current?.isTalking = message.on == true }
        return (commands ? takeCharge() : []) + request(link, device, message, now: now)
    }

    private mutating func takeCharge() -> [Effect] {
        guard var visit = current, !visit.isInCharge else { return [] }
        (visit.isInCharge, visit.isShutOut) = (true, false)
        current = visit
        return [.tookCharge]
    }

    private mutating func request(_ link: String, _ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        switch message.type {
        case .ask: return message.text.map { [.ask(String($0.prefix(2_000)))] } ?? []
        case .answer: return answer(device, message, now: now)
        case .stop: return [.stop]
        case .screen:
            current?.lastPicture = nil
            return [.screen(message.on == true)]
        case .signOut:
            signIn.signOut(device)
            return end(saying: "You signed out.")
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

    private var invited: [String] { links.filter { $0.value == Self.invitationRoom }.map(\.key).sorted() }

    package mutating func pair(sealer: Sealer, now: Date = .now) -> [Effect] {
        do { _ = try signIn.pair(sealer: sealer, now: now) } catch .cantSeal(let why) {
            return [.failed("The device couldn’t be paired: \(why)")] + decline()
        } catch { return [] }
        invitation = nil
        return invited.map { .send($0, .init(.paired)) } + [.save, .rooms]
    }

    public mutating func decline() -> [Effect] {
        signIn.decline()
        invitation = nil
        return invited.flatMap { [.send($0, .init(.declined)), .close($0)] } + [.rooms]
    }

    public mutating func forget(_ device: UUID) -> [Effect] {
        signIn.forget(device)
        missed[device] = nil
        return [.save, .rooms] + (visitor == device ? end(saying: "This device was forgotten.") : [])
    }

    public mutating func disconnect(saying why: String) -> [Effect] {
        guard let device = visitor else { return [] }
        signIn.signOut(device)
        return end(saying: why)
    }

    public mutating func shutOut() -> [Effect] {
        guard var visit = current, visit.isInCharge else { return [] }
        let talk: [Effect] = visit.isTalking ? (visit.link.map { [.hear($0, false)] } ?? []) + [.talk(false)] : []
        (visit.isInCharge, visit.isTalking, visit.isShutOut, visit.questions) = (false, false, true, [:])
        current = visit
        return talk + [.leftCharge]
    }

    public mutating func letIn() { current?.isShutOut = false }

    public mutating func tick(isAtWork: Bool = false, now: Date = .now) -> [Effect] {
        guard var visit = current else { return [] }
        if isAtWork, (try? signIn.used(visit.device, now: now)) != nil { visit.worked = now }
        guard signIn.isSignedIn(visit.device, now: now) else { return end(saying: "Signed out after 10 minutes without use.") }
        defer { if current != nil { current = visit } }
        guard let away = visit.away, now.timeIntervalSince(away) >= Self.awayLimit else { return [] }
        guard now.timeIntervalSince(visit.worked) < Self.awayLimit else { return end() }
        guard !visit.hasLeft else { return [] }
        visit.leave()
        return [.unheard]
    }

    public mutating func ask(_ question: String, detail: String? = nil, choices: (no: String, yes: String) = ("No", "Yes"), about step: Data, faceID: Bool, id: String = UUID().uuidString, now: Date = .now) -> [Effect] {
        guard let device = visitor else { return [] }
        current?.questions[id] = step
        let challenge = faceID ? signIn.challenge(forStep: step, of: device, now: now).base64URL : nil
        var message = PhoneMessage(.question, text: question, id: id, faceID: faceID, challenge: challenge)
        (message.detail, message.choices) = (detail, [choices.no, choices.yes])
        return tell(message)
    }

    public mutating func close(_ question: String) -> [Effect] {
        current?.questions.removeValue(forKey: question) == nil ? [] : tell(.init(.answered, id: question))
    }

    public mutating func askToUnlock(_ text: String, now: Date = .now) -> [Effect] {
        guard let device = visitor else { return [] }
        let id = UUID().uuidString, step = Data("unlock \(id)".utf8)
        current?.unlocks[id] = step
        return tell(.init(.locked, text: text, id: id, on: true, challenge: signIn.challenge(forStep: step, of: device, now: now).base64URL))
    }

    public mutating func tell(_ message: PhoneMessage) -> [Effect] {
        if message.type == .said, let lines = current?.lines { current?.lines = lines.suffix(Self.keptLines - 1) + [message] }
        return current?.post { number in
            var numbered = message
            numbered.number = number
            return .text(numbered)
        } ?? []
    }

    public var phones: PhoneMessage {
        var message = PhoneMessage(.devices)
        message.devices = signIn.devices.map { .init(id: $0.id.uuidString, name: $0.name, lastUsed: $0.lastUsed, here: $0.id == visitor) }
        return message
    }

    public mutating func show(_ picture: Data) -> [Effect] {
        current?.isPictureOnItsWay = true
        current?.lastPicture = picture
        return current?.post { .picture(Self.number($0) + picture) } ?? []
    }

    public mutating func showChange(_ picture: Data) -> [Effect] { awaitsPicture && picture != current?.lastPicture ? show(picture) : [] }

    public mutating func voice(_ id: Int, _ piece: Data) -> [Effect] {
        guard current?.hasLeft == false else { return [.unheard] }
        return current?.post { .voice(Self.number($0) + Self.number(id) + piece) } ?? []
    }

    private static func number(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(truncatingIfNeeded: value).bigEndian) { Data($0) } }

    private mutating func end(saying why: String? = nil) -> [Effect] {
        guard let visit = current else { return [] }
        current = nil
        if visit.hasLeft { missed[visit.device] = visit.lines }
        guard let link = visit.link else { return [.left(visit.device)] }
        return (why.map { [.send(link, .init(.signedOut, text: $0))] } ?? []) + [.close(link), .left(visit.device)]
    }

    private mutating func pairing(_ link: String, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard message.type == .pair, let clientData = message.clientData.flatMap(Data.init(base64URL:)), let attestation = message.attestation.flatMap(Data.init(base64URL:)),
            let key = message.link.flatMap(Data.init(base64URL:)), let pending = try? signIn.offer(clientData: clientData, attestation: attestation, link: key, name: message.name ?? "", now: now)
        else { return [.send(link, .init(.problem, text: "This pairing code didn’t work. Make a new one at the Mac.")), .close(link)] }
        return [.trust(link), .send(link, .init(.offered)), .offered(pending)]
    }

    private mutating func open(_ link: String, _ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard let answer = message.answer,
            (try? signIn.signIn(device, passkey: answer.passkey, clientData: answer.clientData, authenticatorData: answer.authenticatorData, signature: answer.signature, now: now)) != nil
        else { return [.send(link, .init(.problem, text: "Your device couldn’t be checked. Try again.")), .close(link)] }
        if let name = message.name { signIn.rename(device, name) }
        var effects: [Effect] = [.trust(link)], visit = Visit(device: device, link: link), lines = missed.removeValue(forKey: device) ?? []
        if let previous = current, previous.device == device {
            effects += away(now: now) + [.unheard]
            if let old = previous.link, old != link { effects += [.send(old, .init(.signedOut, text: "You signed in again.")), .close(old)] }
            (visit.isInCharge, visit.isShutOut, lines) = (previous.isInCharge, previous.isShutOut, previous.lines)
        } else { effects += end(saying: "Another device signed in.") }
        current = visit
        var signedIn = PhoneMessage(.signedIn, name: signIn.devices.first { $0.id == device }?.name)
        signedIn.token = visit.token.base64URL
        return effects + [.send(link, signedIn)] + lines.flatMap { tell($0) } + [.visit(device), .save]
    }

    private mutating func resume(_ link: String, _ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard let visit = current, visit.device == device, visit.link != link, visit.away.map({ now.timeIntervalSince($0) < Self.awayLimit }) ?? true,
            signIn.isSignedIn(device, now: now), let given = message.token.flatMap(Data.init(base64URL:)), [visit.token, visit.lastToken].contains(where: { $0.map(SHA256.hash) == SHA256.hash(data: given) }),
            let last = message.last, (visit.forgotten...visit.posted).contains(last)
        else { return [.send(link, .init(.signedOut, text: "The link to your Mac closed.")), .close(link)] }
        let left: [Effect] = visit.link.map { [.close($0)] + away(now: now) } ?? []
        guard var visit = current else { return [] }
        (visit.link, visit.away, visit.token, visit.lastToken) = (link, nil, SignIn.random(), given)
        current = visit
        var resumed = PhoneMessage(.resumed)
        (resumed.token, resumed.last) = (visit.token.base64URL, visit.heard)
        return left + [.trust(link), .send(link, resumed)] + visit.outbox.filter { $0.number > last }.map { $0.item.effect(link) }
    }

    private mutating func answer(_ device: UUID, _ message: PhoneMessage, now: Date) -> [Effect] {
        guard let id = message.id else { return [] }
        if let step = current?.unlocks.removeValue(forKey: id) {
            return isApproved(step, device, message, now: now) ? takeCharge() + [.unlock(true)] : [.unlock(false)]
        }
        guard let step = current?.questions.removeValue(forKey: id) else { return [] }
        guard message.yes == true, message.answer != nil else { return [.answer(id, yes: message.yes == true, faceID: false)] }
        let checked = isApproved(step, device, message, now: now)
        return [.answer(id, yes: checked, faceID: checked)]
    }

    private mutating func isApproved(_ step: Data, _ device: UUID, _ message: PhoneMessage, now: Date) -> Bool {
        guard message.yes == true, let signed = message.answer else { return false }
        return (try? signIn.approve(step, by: device, passkey: signed.passkey, clientData: signed.clientData, authenticatorData: signed.authenticatorData, signature: signed.signature, now: now)) != nil
    }
}
