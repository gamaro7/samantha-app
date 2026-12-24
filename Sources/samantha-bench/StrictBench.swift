import Foundation
import Network
import SamanthaRemote

@MainActor
enum StrictBench {
    private static let connecting = Duration.seconds(5)

    static func run(_ helperFile: URL, script: String, page: (Data) -> String, folder: URL, runs: Int) async throws {
        var failures = 0
        for round in 1...runs {
            let key = Data((0..<32).map { _ in UInt8.random(in: 0...255) }), helper = try HelperProcess(helperFile, echo: true)
            defer { helper.stop() }
            try await helper.next { $0.ready == true }
            helper.send(.init(load: script))
            helper.send(.init(listen: [.init(room: "test", key: key)]))
            try await helper.next { $0.listening == ["test"] }
            _ = try await helper.services(atLeast: 1, seconds: 15)
            let phone = try await ChromePhone(page: page(key), address: nil, folder: folder.appending(path: "strict-\(round)"))
            defer { phone.stop() }
            _ = try await phone.evaluate("(phone.run().then(result => { window.result = result }), {})")
            let port = try await door(phone, after: nil), attacks = await attack(port), open = await stays(port)
            var result: [String: Any]?
            for _ in 0..<300 where result == nil {
                result = try await phone.evaluate("({result: window.result ?? null})")["result"] as? [String: Any]
                try await Task.sleep(for: .milliseconds(100))
            }
            let whileLinked = await Knock(port).isOpen
            let again = try await phone.evaluate("phone.dialAgain()"), second = try await door(phone, after: port), secondOpen = await stays(second)
            let left = try await phone.evaluate("phone.callsAndLeaves()"), third = left["port"] as? Int ?? 0, leftOpen = await stays(third)
            _ = try await phone.evaluate("phone.repeatsItself()")
            let reopened = await Knock(third).isOpen
            let passed = result?["connected"] as? Bool == true && again["connected"] as? Bool == true && attacks.allSatisfy(\.isHeld)
                && !whileLinked && !reopened && open < connecting && secondOpen < connecting && leftOpen < .seconds(SideDoor.life + 3)
            if !passed { failures += 1 }
            report("remote strict round \(round)", passed, """
                connected in \(result?["connectMs"] ?? "-") ms with the direct way blocked, then in \(again["connectMs"] ?? "-") ms; \
                20 round trips \(result?["trips"] ?? "-") ms; a \(result?["pictureSize"] ?? "-") byte picture in \(result?["pictureMs"] ?? "-") ms; \
                a link that never signed in closed after \(result?["strangerMs"] ?? "-") ms; \
                the port took callers for \(ms(open)), then \(ms(secondOpen)), and \(ms(leftOpen)) when the device left; \
                \(whileLinked ? "OPEN" : "closed") while linked, \(reopened ? "REOPENED" : "stayed closed") after a repeated request; \
                \(attacks.map(\.summary).joined(separator: ", "))
                """)
        }
        report("remote strict", failures == 0, "\(failures) rounds failed")
    }

    private static func door(_ phone: ChromePhone, after old: Int?) async throws -> Int {
        for _ in 0..<600 {
            if let port = try await phone.evaluate("({port: window.door ?? 0})")["port"] as? Int, port > 0, port != old { return port }
            try await Task.sleep(for: .milliseconds(20))
        }
        throw BenchError("The page never asked for the second way")
    }

    private static func stays(_ port: Int) async -> Duration {
        let start = ContinuousClock.now
        while ContinuousClock.now - start < .seconds(45), await Knock(port).isOpen { try? await Task.sleep(for: .milliseconds(25)) }
        return ContinuousClock.now - start
    }

    private struct Attack {
        let name: String, isHeld: Bool
        var summary: String { "\(name) \(isHeld ? "held off" : "GOT IN")" }
    }

    private static func attack(_ port: Int) async -> [Attack] {
        let unsigned = Data([0, 3, 0, 0, 0x21, 0x12, 0xA4, 0x42] + [UInt8](repeating: 5, count: 12))
        let named = Data([0, 3, 0, 32, 0x21, 0x12, 0xA4, 0x42] + [UInt8](repeating: 5, count: 12) + [0, 6, 0, 4] + Array("eve!".utf8) + [0, 8, 0, 20] + [UInt8](repeating: 1, count: 20))
        async let web = Knock(port).says(Data("GET / HTTP/1.1\r\n\r\n".utf8)), wrong = Knock(port).says(named), frame = Knock(port).says(Data([0x40, 0, 0, 1, 9, 0, 0, 0])), polite = Knock(port).says(unsigned)
        let answers = await (web: web, wrong: wrong, frame: frame, polite: polite)
        return [
            Attack(name: "a web request", isHeld: answers.web.isEmpty), Attack(name: "a wrong key", isHeld: answers.wrong.isEmpty || answers.wrong.prefix(2) == Data([1, 0x13])),
            Attack(name: "data without a key", isHeld: answers.frame.isEmpty), Attack(name: "a caller with no name", isHeld: answers.polite.isEmpty || answers.polite.prefix(2) == Data([1, 0x13])),
        ]
    }
}

private struct Knock {
    let port: Int

    init(_ port: Int) { self.port = port }

    var isOpen: Bool { get async { await connected { _ in true } ?? false } }

    func says(_ bytes: Data) async -> Data {
        await connected { connection in
            connection.send(content: bytes, completion: .idempotent)
            return await withCheckedContinuation { done in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 4_096) { data, _, _, _ in done.resume(returning: data ?? Data()) }
            }
        } ?? Data()
    }

    private func connected<Result: Sendable>(_ use: (NWConnection) async -> Result) async -> Result? {
        guard let host = LocalNetwork.addresses().first, let place = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return nil }
        let connection = NWConnection(host: .init(host), port: place, using: .tcp), states = AsyncStream<NWConnection.State> { stream in connection.stateUpdateHandler = { stream.yield($0) } }
        defer { connection.cancel() }
        connection.start(queue: .global())
        for await state in states {
            switch state {
            case .ready: return await use(connection)
            case .waiting, .failed, .cancelled: return nil
            default: continue
            }
        }
        return nil
    }
}
