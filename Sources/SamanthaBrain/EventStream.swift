import Foundation

/// Sends requests that answer with server-sent events, for every connection.
struct EventStream: Sendable {
    let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 60
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)
    }

    init(session: URLSession) { self.session = session }

    /// The type of the event that `handle` gets for "[DONE]".
    static let done = "stream.done"

    /// Calls `handle` with each JSON event. `handle` returns true once the reply is complete.
    func run(
        _ request: URLRequest, failure: (Int, Data, HTTPURLResponse) -> BrainError,
        handle: ([String: Any]) throws -> Bool
    ) async throws {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else { throw BrainError.unavailable }
            guard http.statusCode == 200 else {
                var body = Data()
                for try await byte in bytes.prefix(64 * 1024) { body.append(byte) }
                throw failure(http.statusCode, body, http)
            }
            for try await line in bytes.lines {
                guard line.hasPrefix("data:") else { continue }
                let payload = line.dropFirst(5).drop { $0 == " " }
                let event = payload == "[DONE]" ? ["type": Self.done] : try? JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any]
                guard let event else { continue }
                if try handle(event) { return }
            }
            throw BrainError.interrupted  // The connection closed before the reply was complete.
        } catch let error as URLError {
            throw Self.translate(error)
        }
    }

    static func translate(_ error: URLError) -> any Error {
        switch error.code {
        case .cancelled: CancellationError()
        case .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed: BrainError.offline
        case .networkConnectionLost: BrainError.interrupted
        default: BrainError.unavailable
        }
    }

    static func post(_ url: URL, _ body: [String: Any], headers: [String: String]) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        // Sorted, so the same request is always the same bytes and stays cached.
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        return request
    }

    static func retryAfter(_ response: HTTPURLResponse) -> TimeInterval? {
        response.value(forHTTPHeaderField: "retry-after").flatMap(TimeInterval.init)
    }
}

/// Runs one turn at a time and cancels it on request.
actor TurnRunner {
    private var current: Task<Void, Never>?

    func start(_ task: Task<Void, Never>) {
        current?.cancel()
        current = task
    }

    func cancel() {
        current?.cancel()
        current = nil
    }

    /// Wraps the work of a turn in a stream that stops the work when nobody is reading.
    nonisolated func stream(
        _ work: @escaping @Sendable (AsyncThrowingStream<BrainEvent, Error>.Continuation) async throws -> Void
    ) -> AsyncThrowingStream<BrainEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await work(continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
            Task { await self.start(task) }
        }
    }
}
