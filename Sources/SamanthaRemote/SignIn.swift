import CryptoKit
import Foundation
import SamanthaCore

public struct PairedDevice: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public internal(set) var name: String
    public internal(set) var passkey: Passkey
    let sealedLink: Data
    let site: String?
    public internal(set) var lastUsed: Date
}

public struct SignIn: Sendable {
    public enum Problem: Error, Equatable {
        case noInvitation, expired, nothingToPair, badLink, unknownDevice, unknownChallenge, signedOut
        case cantSeal(String)
        case passkey(Passkey.Problem)
    }

    public struct Invitation: Sendable {
        public let secret: Data
        public let expires: Date
        public var challenge: Data { Data(HMAC<SHA256>.authenticationCode(for: Data("pair".utf8), using: SymmetricKey(data: secret))) }
    }

    public struct Pending: Equatable, Sendable {
        public let name: String
        public let code: String
        let passkey: Passkey
        let link: Data
    }

    public static let invitationLife: TimeInterval = 120, idle: TimeInterval = 600, challengeLife: TimeInterval = 120
    public static var file: URL { Samantha.folder.appending(path: "Devices.json") }

    public private(set) var devices: [PairedDevice]
    public private(set) var pending: Pending?
    package private(set) var unread: String?
    private var invitation: Invitation?
    private var steps: [Data: (step: Data, device: UUID, expires: Date)] = [:]
    private var openings: [Data: Date] = [:]
    private var lastUse: [UUID: Date] = [:]
    private let origin: String, site: String

    public init(devices: [PairedDevice] = [], origin: String, site: String) { (self.devices, self.origin, self.site) = (devices.filter { $0.site == site }, origin, site) }

    package init(from file: URL, origin: String, site: String) {
        let saved = Result { try OwnFile.load([PairedDevice].self, from: file) }
        self.init(devices: (try? saved.get()) ?? [], origin: origin, site: site)
        if case .failure(let error) = saved, (error as? CocoaError)?.code != .fileReadNoSuchFile { unread = error.localizedDescription }
    }

    package func save(to file: URL) throws { try OwnFile.save(OwnFile.encoder.encode(devices), to: file) }

    public mutating func invite(now: Date = .now) -> Invitation {
        let made = Invitation(secret: Self.random(), expires: now + Self.invitationLife)
        (invitation, pending) = (made, nil)
        return made
    }

    public mutating func offer(clientData: Data, attestation: Data, link: Data, name: String, now: Date = .now) throws(Problem) -> Pending {
        guard let invitation else { throw .noInvitation }
        guard now < invitation.expires else { throw .expired }
        guard link.count == 32 else { throw .badLink }
        let passkey: Passkey
        do { passkey = try Passkey.registered(clientData: clientData, attestation: attestation, expecting: .init(challenge: invitation.challenge, origin: origin, site: site)) } catch { throw .passkey(error) }
        let offered = Pending(name: Self.plain(name), code: Self.code(invitation.secret, passkey.id), passkey: passkey, link: link)
        (self.invitation, pending) = (nil, offered)
        return offered
    }

    package mutating func pair(sealer: Sealer, now: Date = .now) throws(Problem) -> PairedDevice {
        guard let pending else { throw .nothingToPair }
        let id = UUID()
        let sealed: Data
        do { sealed = try sealer.seal(pending.link, for: Self.linkLabel(id)) } catch { throw .cantSeal(error.explained) }
        devices.filter { $0.passkey.id == pending.passkey.id }.forEach { forget($0.id) }
        let device = PairedDevice(id: id, name: pending.name, passkey: pending.passkey, sealedLink: sealed, site: site, lastUsed: now)
        devices.append(device)
        self.pending = nil
        return device
    }

    public mutating func decline() { (invitation, pending) = (nil, nil) }

    package func link(of device: UUID, sealer: Sealer) -> Data? {
        devices.first { $0.id == device }.flatMap { sealer.open($0.sealedLink, for: Self.linkLabel($0.id)) }
    }

    public mutating func signIn(_ device: UUID, passkey id: Data, clientData: Data, authenticatorData: Data, signature: Data, now: Date = .now) throws(Problem) {
        openings = openings.filter { now < $0.value }
        guard let challenge = Self.challenge(in: clientData), openings[challenge] == nil, let made = Self.time(of: challenge),
            abs(now.timeIntervalSince(made)) <= Self.challengeLife
        else { throw .unknownChallenge }
        try verify(device, passkey: id, challenge: challenge, clientData: clientData, authenticatorData: authenticatorData, signature: signature, now: now)
        openings[challenge] = made + 2 * Self.challengeLife
        lastUse[device] = now
    }

    public mutating func challenge(forStep step: Data, of device: UUID, now: Date = .now) -> Data {
        steps = steps.filter { now < $0.value.expires }
        let challenge = Self.random()
        steps[challenge] = (step, device, now + Self.challengeLife)
        return challenge
    }

    public mutating func approve(_ step: Data, by device: UUID, passkey id: Data, clientData: Data, authenticatorData: Data, signature: Data, now: Date = .now) throws(Problem) {
        guard let challenge = Self.challenge(in: clientData), let issued = steps[challenge], issued.step == step, issued.device == device, now < issued.expires
        else { throw .unknownChallenge }
        steps[challenge] = nil
        guard isSignedIn(device, now: now) else { throw .signedOut }
        try verify(device, passkey: id, challenge: challenge, clientData: clientData, authenticatorData: authenticatorData, signature: signature, now: now)
        lastUse[device] = now
    }

    public func isSignedIn(_ device: UUID, now: Date = .now) -> Bool {
        devices.contains { $0.id == device } && lastUse[device].map { now.timeIntervalSince($0) < Self.idle } == true
    }

    public mutating func used(_ device: UUID, now: Date = .now) throws(Problem) {
        guard isSignedIn(device, now: now) else { throw .signedOut }
        lastUse[device] = now
    }

    mutating func rename(_ device: UUID, _ name: String) {
        guard let index = devices.firstIndex(where: { $0.id == device }) else { return }
        devices[index].name = Self.plain(name)
    }

    public mutating func signOut(_ device: UUID) { lastUse[device] = nil }

    public mutating func forget(_ device: UUID) {
        devices.removeAll { $0.id == device }
        lastUse[device] = nil
        steps = steps.filter { $0.value.device != device }
    }

    private mutating func verify(_ device: UUID, passkey id: Data, challenge: Data, clientData: Data, authenticatorData: Data, signature: Data, now: Date) throws(Problem) {
        guard let index = devices.firstIndex(where: { $0.id == device }), devices[index].passkey.id == id else { throw .unknownDevice }
        do {
            try devices[index].passkey.signedIn(clientData: clientData, authenticatorData: authenticatorData, signature: signature, expecting: .init(challenge: challenge, origin: origin, site: site))
        } catch { throw .passkey(error) }
        devices[index].lastUsed = now
    }

    private static func challenge(in clientData: Data) -> Data? {
        ((try? JSONSerialization.jsonObject(with: clientData)) as? [String: Any])?["challenge"].flatMap { $0 as? String }.flatMap(Data.init(base64URL:))
    }

    private static func time(of challenge: Data) -> Date? {
        guard challenge.count == 32 else { return nil }
        let milliseconds = challenge.prefix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
        return Date(timeIntervalSince1970: Double(milliseconds) / 1_000)
    }

    static func random() -> Data { Data(SymmetricKey(size: .bits256).withUnsafeBytes(Array.init)) }

    private static func linkLabel(_ device: UUID) -> String { "Phone link \(device.uuidString)" }

    static func code(_ secret: Data, _ passkey: Data) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: Data("code".utf8) + passkey, using: SymmetricKey(data: secret))
        let number = Data(mac).prefix(4).reduce(UInt32(0)) { $0 << 8 | UInt32($1) } % 10_000
        return String(format: "%04u", number)
    }

    static func plain(_ name: String) -> String {
        let spaced = String(String.UnicodeScalarView(name.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "." ? $0 : " " }))
        let kept = spaced.split(separator: " ").reduce(into: "") { kept, word in
            if kept.count + word.count + 1 <= 40 { kept += (kept.isEmpty ? "" : " ") + word }
        }
        return kept.isEmpty ? "A device" : kept
    }
}
