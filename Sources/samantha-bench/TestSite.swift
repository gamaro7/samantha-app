import Foundation
import Network
import Synchronization

final class TestSite: Sendable {
    private struct Visits { var loads: [String: Int] = [:], held: [NWConnection] = [] }

    private let listener: NWListener, visits = Mutex(Visits())
    var address: String { "http://localhost:\(listener.port?.rawValue ?? 0)" }

    init() async throws {
        let options = NWParameters.tcp
        options.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: options)
        listener.newConnectionHandler = { [weak self] in self?.answer($0) }
        listener.start(queue: .global(qos: .userInitiated))
        for _ in 0..<100 where (listener.port?.rawValue ?? 0) == 0 { try await Task.sleep(for: .milliseconds(20)) }
        guard listener.port?.rawValue ?? 0 > 0 else { throw BenchError("The test site didn't start") }
    }

    func loads(of path: String) -> Int { visits.withLock { $0.loads[path] ?? 0 } }

    func close() {
        listener.cancel()
        visits.withLock { visits in
            visits.held.forEach { $0.cancel() }
            visits.held = []
        }
    }

    private func answer(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            guard let self, let line = data.map({ String(decoding: $0, as: UTF8.self) })?.split(separator: "\r\n").first else { return connection.cancel() }
            let path = String(line.split(separator: " ").dropFirst().first ?? "/")
            let load = visits.withLock { visits in
                visits.loads[path, default: 0] += 1
                return visits.loads[path]!
            }
            reply(to: path, isFirst: load == 1, on: connection)
        }
    }

    private func reply(to path: String, isFirst: Bool, on connection: NWConnection) {
        let words = (1...8).map { "<p style='height:70px;margin:8px;color:white;background:hsl(\($0 * 40) 60% 35%)'>Part \($0) of a page that has come at last</p>" }.joined()
        let page = "<!doctype html><title>Page \(path)</title><h1>This is \(path)</h1>" + words
        switch path.split(separator: "/").first {
        case "never", "silent" where isFirst: hold(connection)
        case "shell" where isFirst: send("<!doctype html><title>Loading</title><body></body>", on: connection)
        case "script" where isFirst: send("<!doctype html><title>Loading</title><body><script src=/never></script>" + words, on: connection)
        case "late": DispatchQueue.global().asyncAfter(deadline: .now() + 6) { self.send(page, on: connection) }
        case "file": send("a file", as: "application/octet-stream\r\nContent-Disposition: attachment; filename=samantha-test.bin", on: connection)
        default: send(page, on: connection)
        }
    }

    private func hold(_ connection: NWConnection) { visits.withLock { $0.held.append(connection) } }

    private func send(_ body: String, as kind: String = "text/html", on connection: NWConnection) {
        connection.send(content: Data((Self.head(kind, length: body.utf8.count) + body).utf8), completion: .contentProcessed { _ in connection.cancel() })
    }

    private static func head(_ kind: String, length: Int) -> String {
        "HTTP/1.1 200 OK\r\nContent-Type: \(kind)\r\nContent-Length: \(length)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
    }
}
