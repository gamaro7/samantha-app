import AppKit

public struct ShownWindow: Sendable {
    public struct Listed: Sendable {
        public let number: Int, pid: pid_t, layer: Int, frame: CGRect

        public static func all() -> [Listed] {
            (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []).compactMap { one in
                guard let number = one[kCGWindowNumber as String] as? Int, let pid = one[kCGWindowOwnerPID as String] as? pid_t, let layer = one[kCGWindowLayer as String] as? Int,
                      let bounds = one[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
                return Listed(number: number, pid: pid, layer: layer, frame: frame)
            }
        }
    }

    public let number: Int, app: NSRunningApplication, home: CGRect, isFull: Bool
    private let element: AXElement

    public init?(of app: NSRunningApplication, neverSeen: Set<String> = []) {
        guard app.processIdentifier != getpid(), !ScreenCapture.isSecret(app.bundleIdentifier ?? "", neverSeen) else { return nil }
        let running = AXElement.app(app.processIdentifier), listed = Listed.all().filter { $0.pid == app.processIdentifier && $0.layer == 0 }
        let focused = [kAXFocusedWindowAttribute, kAXMainWindowAttribute].compactMap(running.element)
        let others = running.elements(kAXWindowsAttribute).filter { $0.string(kAXSubroleAttribute) != kAXUnknownSubrole }
        for element in focused + others {
            guard let frame = element.frame, let match = listed.first(where: { $0.frame == frame }) else { continue }
            (number, self.app, home, self.element, isFull) = (match.number, app, frame, element, element.fillsScreen)
            return
        }
        return nil
    }

    @concurrent public static func now(of app: NSRunningApplication?, neverSeen: Set<String>) async -> ShownWindow? { app.flatMap { ShownWindow(of: $0, neverSeen: neverSeen) } }

    @concurrent public static func playing(front: NSRunningApplication?, neverSeen: Set<String>) async -> ShownWindow? {
        let playing = Playing.apps(), inFront = front?.processIdentifier
        for pid in playing.sorted(by: { ($0 != inFront ? 1 : 0, $0) < ($1 != inFront ? 1 : 0, $1) }) {
            if let app = NSRunningApplication(processIdentifier: pid), let window = ShownWindow(of: app, neverSeen: neverSeen) { return window }
        }
        return nil
    }

    public var frame: CGRect? { element.frame }
    public var title: String? { element.string(kAXTitleAttribute) }
    public var fillsScreen: Bool { element.fillsScreen }

    @concurrent public func now() async -> (frame: CGRect?, fillsScreen: Bool, listed: [Listed]) { (frame, fillsScreen, Listed.all()) }

    public func isOnScreen() async -> Bool { await now().listed.contains { $0.number == number } }

    @concurrent public func stillPlays() async -> Bool { Playing.apps().contains(app.processIdentifier) }

    public func isNamed(in order: String) -> Bool { app.localizedName.map(order.localizedStandardContains) == true }

    @concurrent public func comeForward() async {
        app.activate()
        element.perform(kAXRaiseAction)
    }

    @concurrent public func goHome() async throws {
        var asked = home
        for _ in 0..<3 where element.frame != home {
            let taken = try await take(asked)
            asked.size = CGSize(width: asked.width + home.width - taken.width, height: asked.height + home.height - taken.height)
        }
    }

    @concurrent public func fit(_ place: CGRect) async throws {
        let taken = try await take(place)
        element.move(to: CGPoint(x: (place.midX - taken.width / 2).rounded(), y: (place.midY - taken.height / 2).rounded()))
        _ = try await settled()
    }

    private func take(_ place: CGRect) async throws -> CGRect {
        for step in [{ element.move(to: place.origin) }, { element.resize(to: place.size) }, { element.move(to: place.origin) }] {
            try Task.checkCancellation()
            _ = step()
        }
        return try await settled()
    }

    private func settled() async throws -> CGRect {
        var last = element.frame ?? .zero, same = 0
        for _ in 0..<100 where same < 3 {
            try await Task.sleep(for: .milliseconds(10))
            let now = element.frame ?? .zero
            (same, last) = (now == last ? same + 1 : 0, now)
        }
        return last
    }
}
