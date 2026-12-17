import Foundation
import Network

/// Waits on 127.0.0.1 for the browser to come back from a sign-in page.
final class LoopbackListener: Sendable {
    static let path = "/auth/callback"
    private let listener: NWListener
    private let queue = DispatchQueue(label: "samantha.sign-in")
    private let callbacks: AsyncStream<URLComponents>
    private let found: AsyncStream<URLComponents>.Continuation

    init() throws {
        let parameters = NWParameters.tcp
        // Loopback only, so nothing else on the network can reach it.
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
        (callbacks, found) = AsyncStream.makeStream()
    }

    /// Starts listening. Returns the address to give the sign-in page.
    func start() async throws -> String {
        let (states, state) = AsyncStream<NWListener.State>.makeStream()
        listener.stateUpdateHandler = { state.yield($0) }
        listener.newConnectionHandler = { [found, queue] connection in
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 32 * 1024) { data, _, _, _ in
                let requestLine = data.flatMap { String(data: $0, encoding: .utf8) }?.split(separator: "\r\n").first ?? ""
                let parts = requestLine.split(separator: " ")
                let address = parts.count == 3 && parts[0] == "GET" ? URLComponents(string: String(parts[1])) : nil
                let matches = address?.path == Self.path
                let text = matches ? "All done. You can close this window." : "Not found."
                let reply = "HTTP/1.1 \(matches ? "200 OK" : "404 Not Found")\r\nContent-Type: text/plain; charset=utf-8\r\n"
                    + "Content-Length: \(text.utf8.count)\r\nConnection: close\r\n\r\n\(text)"
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
                if matches, let address { found.yield(address) }
            }
        }
        listener.start(queue: queue)
        for await state in states {
            switch state {
            case .ready:
                guard let port = listener.port else { throw BrainError.unavailable }
                return "http://127.0.0.1:\(port.rawValue)\(Self.path)"
            case .failed, .cancelled: throw BrainError.unavailable
            default: continue
            }
        }
        throw CancellationError()
    }

    /// The first callback, or nil once stopped.
    func callback() async -> URLComponents? { await callbacks.first { _ in true } }

    func stop() {
        listener.cancel()
        found.finish()
    }
}
