import Darwin
import Network

public enum LocalNetwork {
    public static func addresses() -> [String] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return [] }
        defer { freeifaddrs(first) }
        return sequence(first: first, next: { $0?.pointee.ifa_next }).compactMap { each -> String? in
            guard let each = each?.pointee, let address = each.ifa_addr, address.pointee.sa_family == UInt8(AF_INET) else { return nil }
            let flags = Int32(bitPattern: each.ifa_flags)
            guard flags & (IFF_UP | IFF_RUNNING) == IFF_UP | IFF_RUNNING, flags & (IFF_LOOPBACK | IFF_POINTOPOINT) == 0 else { return nil }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
            let host = String(decoding: text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
            return host.hasPrefix("169.254.") ? nil : host
        }
    }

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
