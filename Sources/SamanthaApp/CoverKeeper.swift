import SamanthaControl
import SamanthaCore

@MainActor
protocol Covering: AnyObject {
    var isUp: Bool { get }
    var hidesScreens: Bool { get }
    var problem: String? { get set }
    func raise(_ look: Cover.Look?, accent: String) throws
    func fit(_ look: Cover.Look?, accent: String)
    func wear(_ look: Cover.Look?, accent: String)
    func lower()
}

@MainActor
final class CoverKeeper {
    struct Mac {
        let mayLock: @MainActor () throws -> Void
        let isLocked: @MainActor () -> Bool
        let lock: @MainActor () async throws -> Void
        let hold: @MainActor (Bool) -> Bool
    }

    private let cover: any Covering, mac: Mac, pause: Duration
    private var locking: Task<Void, Never>?
    var changed: (Bool) -> Void = { _ in }
    var failed: (String) -> Void = { _ in }

    init(_ cover: any Covering, _ mac: Mac, pause: Duration = ScreenLock.pause) { (self.cover, self.mac, self.pause) = (cover, mac, pause) }

    var isUp: Bool { cover.isUp }
    var hidesScreens: Bool { cover.hidesScreens }
    var isMacLocked: Bool { mac.isLocked() }

    var isDeviceInCharge = false {
        didSet { settle() }
    }

    func raise(_ look: Cover.Look?, accent: String) throws {
        try mac.mayLock()
        if isDeviceInCharge {
            stopLocking()
            cover.problem = nil
        } else if locking != nil { throw Cover.Failure.locking }
        let wasUp = isUp
        if !wasUp { try cover.raise(look, accent: accent) } else if look != nil, !hidesScreens { cover.wear(look, accent: accent) }
        guard mac.hold(true) else {
            if !wasUp, !isDeviceInCharge { lower() }
            throw Cover.Failure.notHeld
        }
        if !wasUp { changed(true) }
    }

    func fit(_ look: Cover.Look?, accent: String) { cover.fit(look, accent: accent) }

    func wear(_ look: Cover.Look?, accent: String) {
        if look == nil, hidesScreens, !isDeviceInCharge { return lock() }
        cover.wear(look, accent: accent)
        settle()
    }

    func settle() {
        guard isUp, !isDeviceInCharge, mac.isLocked() || !hidesScreens else { return }
        if mac.isLocked() { stopLocking() }
        lock()
    }

    func lock() {
        guard locking == nil else { return }
        locking = Task {
            while await !locks(), isUp, !Task.isCancelled { try? await Task.sleep(for: pause) }
            if !Task.isCancelled { locking = nil }
        }
    }

    func lockNow() async throws {
        do { try await mac.lock() } catch {
            if isUp, !isDeviceInCharge, !Task.isCancelled { lock() }
            throw error
        }
        settle()
    }

    func leave() async -> Bool {
        guard isUp else { return true }
        stopLocking()
        let isLocked = await locks()
        if !isLocked { lock() }
        return isLocked
    }

    private func locks() async -> Bool {
        do {
            try await mac.lock()
            try Task.checkCancellation()
        } catch {
            let isNew = cover.problem != error.explained
            guard !Task.isCancelled else { return false }
            if isUp { cover.problem = error.explained }
            if isNew { failed(error.explained) }
            return false
        }
        lower()
        return true
    }

    private func stopLocking() {
        locking?.cancel()
        locking = nil
    }

    private func lower() {
        let wasUp = isUp
        _ = mac.hold(false)
        cover.lower()
        if wasUp { changed(false) }
    }
}
