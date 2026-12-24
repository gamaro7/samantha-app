import Foundation
import Synchronization

package final class FakeServer: URLProtocol, @unchecked Sendable {
    package struct Reply: Sendable {
        let status: Int, headers: [String: String], chunks: [Data], cutWhen: (@Sendable () -> Bool)?

        package init(status: Int = 200, headers: [String: String] = [:], chunks: [String] = []) {
            self.init(status: status, headers: headers, body: chunks.map { Data($0.utf8) })
        }

        package init(status: Int = 200, headers: [String: String] = [:], body: [Data], cutWhen: (@Sendable () -> Bool)? = nil) {
            (self.status, self.headers, chunks, self.cutWhen) = (status, headers, body, cutWhen)
        }
    }

    nonisolated(unsafe) private static var replies: [String: @Sendable (URLRequest) -> Reply] = [:]
    private static let lock = NSLock()

    package static func session(_ reply: Reply) -> URLSession { session { _ in reply } }

    package static func session(_ reply: @escaping @Sendable (URLRequest) -> Reply) -> URLSession {
        let id = UUID().uuidString
        lock.withLock { replies[id] = reply }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FakeServer.self]
        configuration.httpAdditionalHeaders = ["x-test": id]
        return URLSession(configuration: configuration)
    }

    override package class func canInit(with request: URLRequest) -> Bool { true }
    override package class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    private let isStopped = Mutex(false)

    override package func stopLoading() { isStopped.withLock { $0 = true } }
    override package func startLoading() {
        let id = request.value(forHTTPHeaderField: "x-test") ?? ""
        guard let reply = Self.lock.withLock({ Self.replies[id] })?(request), let url = request.url else { return }
        let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!
        if (300..<400).contains(reply.status), let next = reply.headers["Location"].flatMap({ URL(string: $0) }) {
            var following = request
            following.url = next
            client?.urlProtocol(self, wasRedirectedTo: following, redirectResponse: response)
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for chunk in reply.chunks { client?.urlProtocol(self, didLoad: chunk) }
        guard let isTime = reply.cutWhen else { client?.urlProtocolDidFinishLoading(self); return }
        Thread.detachNewThread { [self] in
            while !isStopped.withLock({ $0 }), !isTime() { usleep(5_000) }
            if !isStopped.withLock({ $0 }) { client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost)) }
        }
    }
}
