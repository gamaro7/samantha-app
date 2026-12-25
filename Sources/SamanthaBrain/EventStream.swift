import Foundation

struct EventStream: Sendable {
    let session: URLSession

    init(silence: TimeInterval = 60) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = silence
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)
    }

    init(session: URLSession) { self.session = session }

    static let done = "stream.done"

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
            throw BrainError.interrupted
        } catch let error as URLError {
            throw Self.translate(error)
        }
    }

    @discardableResult
    func check(_ request: URLRequest, failure: (Int, Data, HTTPURLResponse) -> BrainError) async throws -> Data {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw BrainError.unavailable }
            if http.statusCode != 200 { throw failure(http.statusCode, data, http) }
            return data
        } catch let error as URLError {
            throw Self.translate(error)
        }
    }

    private static func translate(_ error: URLError) -> any Error {
        switch error.code {
        case .cancelled: CancellationError()
        case .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed: BrainError.offline
        case .networkConnectionLost: BrainError.interrupted
        default: BrainError.unavailable
        }
    }

    static func request(_ url: URL, _ body: [String: Any]? = nil, key: String?) throws -> URLRequest {
        let headers = key.map { ["Authorization": "Bearer \($0)"] } ?? [:]
        if let body { return try post(url, body, headers: headers) }
        var request = URLRequest(url: url)
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    static func post(_ url: URL, _ body: [String: Any], headers: [String: String]) throws -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in headers { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
        return request
    }

    static func retryAfter(_ response: HTTPURLResponse) -> TimeInterval? {
        response.value(forHTTPHeaderField: "retry-after").flatMap(TimeInterval.init)
    }
}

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

    nonisolated func stream(
        isAside: Bool, _ work: @escaping @Sendable (AsyncThrowingStream<BrainEvent, Error>.Continuation) async throws -> Void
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
            if !isAside { Task { await self.start(task) } }
        }
    }
}
