import Foundation
import Network
import SamanthaRemote

@MainActor
final class DoorServer {
    private final class Visitor {
        let connection: NWConnection
        var links: [UInt16: NWConnection] = [:], unsent = 0

        init(_ connection: NWConnection) { self.connection = connection }
    }

    private static let mostUnsent = 512 * 1_024

    private var door = SideDoor(hosts: []), listener: NWListener?, opening: Task<NWListener, any Error>?, visitors: [Int: Visitor] = [:]

    func handle(_ body: Any) async -> (Any?, String?) {
        guard let order = body as? [String: Any] else { return (nil, "Not an order") }
        if let user = order["shut"] as? String {
            door.shut(user, now: .now)
            closeWhatIsOver()
        } else if let user = order["user"] as? String, let ports = order["ports"] as? [Int] {
            door.allow(user, ports: Set(ports.compactMap { UInt16(exactly: $0) }))
            return (door.hosts.first, nil)
        } else {
            do { return (try await open(), nil) } catch { return (nil, error.localizedDescription) }
        }
        return (true, nil)
    }

    func closeWhatIsOver() {
        for id in door.overdue(now: .now) { end(id) }
        guard !door.isOpen(now: .now), opening == nil else { return }
        listener?.cancel()
        listener = nil
    }

    private func open() async throws -> [String: Any]? {
        let hosts = LocalNetwork.addresses()
        guard !hosts.isEmpty else { return nil }
        door.hosts = hosts
        let invitation = door.invite(now: .now), work = opening ?? Task { try await listen() }
        opening = work
        defer { opening = nil }
        let port = try await work.value.port?.rawValue ?? 0
        return ["hosts": hosts, "port": Int(port), "user": invitation.user, "pass": invitation.pass]
    }

    private func listen() async throws -> NWListener {
        if let listener { return listener }
        let quick = NWProtocolTCP.Options(), how: NWParameters
        quick.noDelay = true
        how = NWParameters(tls: nil, tcp: quick)
        how.acceptLocalOnly = true
        let made = try NWListener(using: how, on: .any)
        made.newConnectionLimit = SideDoor.strangers
        made.newConnectionHandler = { [weak self] connection in MainActor.assumeIsolated { self?.came(connection) } }
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, any Error>) in
            made.stateUpdateHandler = { state in
                switch state {
                case .ready: ready.resume()
                case .failed(let error), .waiting(let error): ready.resume(throwing: error)
                default: return
                }
                made.stateUpdateHandler = nil
            }
            made.start(queue: .main)
        }
        listener = made
        return made
    }

    private func came(_ connection: NWConnection) {
        listener?.newConnectionLimit = SideDoor.strangers
        guard let id = door.came(now: .now) else { return connection.cancel() }
        visitors[id] = Visitor(connection)
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: MainActor.assumeIsolated { self?.end(id) }
            default: break
            }
        }
        connection.start(queue: .main)
        hear(connection, id)
    }

    private func hear(_ connection: NWConnection, _ id: Int) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isOver, error in
            MainActor.assumeIsolated {
                guard let self, self.visitors[id] != nil else { return }
                if let data { self.apply(self.door.received(data, from: id, now: .now), to: id) }
                if isOver || error != nil { self.end(id) } else { self.hear(connection, id) }
            }
        }
    }

    private func apply(_ effects: [SideDoor.Effect], to id: Int) {
        for effect in effects {
            switch effect {
            case .send(let data): send(data, to: id)
            case .forward(let data, let port): link(id, port)?.send(content: data, completion: .idempotent)
            case .close: visitors[id]?.connection.send(content: nil, isComplete: true, completion: .contentProcessed { [weak self] _ in MainActor.assumeIsolated { self?.end(id) } })
            }
        }
    }

    private func send(_ data: Data, to id: Int) {
        guard let visitor = visitors[id], visitor.unsent < Self.mostUnsent else { return }
        visitor.unsent += data.count
        visitor.connection.send(content: data, completion: .contentProcessed { [weak self] _ in MainActor.assumeIsolated { self?.visitors[id]?.unsent -= data.count } })
    }

    private func link(_ id: Int, _ port: UInt16) -> NWConnection? {
        guard let visitor = visitors[id], let place = NWEndpoint.Port(rawValue: port) else { return nil }
        if let known = visitor.links[port] { return known }
        let link = NWConnection(host: .ipv4(.loopback), port: place, using: .udp)
        visitor.links[port] = link
        link.start(queue: .main)
        answer(link, port, id)
        return link
    }

    private func answer(_ link: NWConnection, _ port: UInt16, _ id: Int) {
        link.receiveMessage { [weak self] data, _, _, error in
            MainActor.assumeIsolated {
                guard let self, self.visitors[id] != nil, error == nil else { return }
                if let data, let whole = self.door.wrapped(data, from: port, to: id) { self.send(whole, to: id) }
                self.answer(link, port, id)
            }
        }
    }

    private func end(_ id: Int) {
        door.left(id)
        guard let visitor = visitors.removeValue(forKey: id) else { return }
        visitor.links.values.forEach { $0.cancel() }
        visitor.connection.cancel()
    }
}
