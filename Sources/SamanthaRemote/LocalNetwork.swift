import Network

package enum LocalNetwork {
    package static func isRefused() async -> Bool {
        let probe = NWConnection(host: "224.0.0.251", port: 5_353, using: .udp)
        defer { probe.cancel() }
        let states = AsyncStream<NWConnection.State> { stream in probe.stateUpdateHandler = { stream.yield($0) } }
        probe.start(queue: .global())
        for await state in states {
            switch state {
            case .waiting: return probe.currentPath?.unsatisfiedReason == .localNetworkDenied
            case .ready, .failed, .cancelled: return false
            default: continue
            }
        }
        return false
    }
}
