import Foundation
import SamanthaCore
import SamanthaRemote
import SamanthaTesting

enum SignInBench {
    private typealias Answer = (passkey: Data, clientData: Data, authenticatorData: Data, signature: Data, at: Date)

    static func run(_ options: Options) throws {
        let site = "example.github.io", origin = "https://example.github.io", clock = ContinuousClock()
        let folder = FileManager.default.temporaryDirectory.appending(path: "samantha-signin-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        var signIn = SignIn(origin: origin, site: site), phone = SoftPasskey(site: site, origin: origin)
        phone.count = 1
        let made = phone.register(signIn.invite().challenge), link = Data(repeating: 3, count: 32)
        _ = try signIn.offer(clientData: made.clientData, attestation: made.attestation, link: link, name: "Safari on iPhone")
        let device = try signIn.pair(sealer: Sealer(file: folder.appending(path: "Seal"), chip: .software))
        var genuine: [Duration] = []
        var used: [Answer] = []
        for _ in 0..<20 {
            let signed = phone.sign(SoftPasskey.opening())
            genuine.append(try clock.measure { try signIn.signIn(device.id, passkey: phone.id, clientData: signed.clientData, authenticatorData: signed.authenticatorData, signature: signed.signature) })
            used.append((phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now))
        }

        let kinds: [(String, (inout SignIn) -> Answer)] = [
            ("another key", { _ in
                var stranger = SoftPasskey(site: site, origin: origin)
                let signed = stranger.sign(SoftPasskey.opening())
                return (phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now)
            }),
            ("replayed", { _ in used.randomElement()! }),
            ("another page", { _ in
                var copy = phone
                let signed = copy.sign(SoftPasskey.opening(), origin: "https://evil.example")
                return (phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now)
            }),
            ("another site", { _ in
                var copy = phone
                let signed = copy.sign(SoftPasskey.opening())
                return (phone.id, signed.clientData, Data(repeating: 0xAB, count: 32) + signed.authenticatorData.dropFirst(32), signed.signature, .now)
            }),
            ("no Face ID", { _ in
                var copy = phone
                copy.hasFaceID = false
                let signed = copy.sign(SoftPasskey.opening())
                return (phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now)
            }),
            ("cloned counter", { _ in
                var copy = phone
                copy.count = 1
                let signed = copy.sign(SoftPasskey.opening())
                return (phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now)
            }),
            ("a step's challenge", { signIn in
                var copy = phone
                let signed = copy.sign(signIn.challenge(forStep: Data(repeating: 1, count: 32), of: device.id))
                return (phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now)
            }),
            ("expired", { _ in
                var copy = phone
                let signed = copy.sign(SoftPasskey.opening(at: .now - SignIn.challengeLife - 1))
                return (phone.id, signed.clientData, signed.authenticatorData, signed.signature, .now)
            }),
            ("random bytes", { _ in (phone.id, random(0...400), random(0...200), random(0...80), .now) }),
            ("one byte changed", { _ in
                var copy = phone
                let signed = copy.sign(SoftPasskey.opening())
                var parts = [signed.clientData, signed.authenticatorData, signed.signature]
                let part = Int.random(in: 0..<3), at = Int.random(in: 0..<parts[part].count)
                parts[part][at] ^= UInt8.random(in: 1...255)
                return (phone.id, parts[0], parts[1], parts[2], .now)
            }),
        ]

        let tries = options.int("runs", 1_000)
        var accepted = 0, times: [Duration] = [], problems: [String: [String: Int]] = [:]
        for index in 0..<tries {
            let (name, forge) = kinds[index % kinds.count]
            let answer = forge(&signIn)
            var problem = "accepted"
            times.append(clock.measure {
                do {
                    try signIn.signIn(device.id, passkey: answer.passkey, clientData: answer.clientData, authenticatorData: answer.authenticatorData, signature: answer.signature, now: answer.at)
                    accepted += 1
                } catch { problem = "\(error)" }
            })
            problems[name, default: [:]][problem, default: 0] += 1
        }

        let large = 1 << 20, blobs = (0..<4).map { _ in random(large...large) }
        let broken: [(String, () -> Void)] = [
            ("1 MB answer", { try? signIn.signIn(device.id, passkey: phone.id, clientData: blobs[0], authenticatorData: blobs[1], signature: blobs[2]) }),
            ("1 MB pairing", { tryPairing(blobs[3]) }),
            ("100,000 nested arrays", { tryPairing(Data(repeating: 0x81, count: 100_000) + Data([0x00])) }),
            ("a 4 GB length", { tryPairing(Data([0xA1, 0x68]) + Data("authData".utf8) + Data([0x5A, 0xFF, 0xFF, 0xFF, 0xFF, 0x00])) }),
            ("1,000 repeated keys", { tryPairing(Data([0xB9, 0x03, 0xE8]) + Data((0..<1_000).flatMap { _ in [0x01, 0x01] as [UInt8] })) }),
        ]
        func tryPairing(_ attestation: Data) {
            var other = SignIn(origin: origin, site: site)
            _ = try? other.offer(clientData: phone.clientData("webauthn.create", other.invite().challenge), attestation: attestation, link: link, name: "Phone")
        }
        let brokenTimes = broken.map { name, attempt in "\(name) \(ms(clock.measure(attempt)))" }

        let signed = phone.sign(SoftPasskey.opening())
        let stillWorks = (try? signIn.signIn(device.id, passkey: phone.id, clientData: signed.clientData, authenticatorData: signed.authenticatorData, signature: signed.signature)) != nil
        for (name, _) in kinds { print("  \(name): \(problems[name, default: [:]].sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))") }
        report("signin", accepted == 0 && stillWorks,
            "\(accepted) of \(tries) forged or replayed answers accepted, each refused in \(spread(times)); real sign-in \(spread(genuine)); \(brokenTimes.joined(separator: ", ")); the real phone \(stillWorks ? "still signs in" : "is SHUT OUT")")
    }

    private static func random(_ length: ClosedRange<Int>) -> Data { Data((0..<Int.random(in: length)).map { _ in UInt8.random(in: 0...255) }) }
}
