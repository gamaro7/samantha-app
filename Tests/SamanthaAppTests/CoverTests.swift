import AppKit
import SamanthaControl
import SamanthaCore
import SamanthaTesting
import Testing

@testable import SamanthaApp

@MainActor final class PaperCover: Covering {
    private(set) var isUp = false, look: Cover.Look?
    var problem: String?, startsWithout: Cover.Failure?, tell: (String) -> Void = { _ in }
    var hidesScreens: Bool { look != nil }

    func raise(_ look: Cover.Look?, accent: String) throws {
        if let startsWithout { throw startsWithout }
        (isUp, self.look) = (true, look)
        tell("up")
    }

    func fit(_ look: Cover.Look?, accent: String) { self.look = look }
    func wear(_ look: Cover.Look?, accent: String) { if isUp { self.look = look } }
    func lower() {
        if isUp { tell("down") }
        (isUp, look, problem) = (false, nil, nil)
    }
}

@MainActor final class PaperMac {
    var isLocked = false, refusals = 0, canHold = true, mayLock = true
    private(set) var log: [String] = [], told: [String] = []
    let cover = PaperCover()
    private(set) var keeper: CoverKeeper!

    init() {
        keeper = CoverKeeper(cover, .init(mayLock: { [self] in if !mayLock { throw ScreenLock.Failure.noKey } }, isLocked: { [self] in isLocked }, lock: { [self] in
            await Task.yield()
            try Task.checkCancellation()
            guard !isLocked else { return }
            guard refusals == 0 else {
                refusals -= 1
                log.append("refused")
                throw ScreenLock.Failure.refused
            }
            isLocked = true
            log.append("locked")
        }, hold: { [self] on in
            log.append(on ? "held" : "let go")
            return on && canHold
        }), pause: .milliseconds(20))
        keeper.failed = { [self] in told.append($0) }
        cover.tell = { [self] in log.append($0) }
    }

    func comes(to end: [String]) async -> Bool { await becomes { $0.log == end } }

    func becomes(_ wanted: (PaperMac) -> Bool) async -> Bool {
        for _ in 0..<2_500 {
            if wanted(self) { return await stays(log) }
            try? await Task.sleep(for: .milliseconds(2))
        }
        return false
    }

    func stays(_ now: [String]) async -> Bool {
        for _ in 0..<40 where log == now { try? await Task.sleep(for: .milliseconds(2)) }
        return log == now
    }
}

@MainActor private func covered(_ look: Cover.Look? = .animation, byDevice: Bool = false) throws -> PaperMac {
    let mac = PaperMac()
    mac.keeper.isDeviceInCharge = byDevice
    try mac.keeper.raise(look, accent: "")
    #expect(mac.keeper.isUp && mac.log == up)
    return mac
}

private let up = ["up", "held"], lockedThenDown = up + ["locked", "let go", "down"]

@MainActor @Suite struct CoverKeeperTests {
    @Test(arguments: [true, false]) func onceUpItStaysWhoeverLeavesUntilATouchLocks(_ isFromDevice: Bool) async throws {
        let mac = try covered(byDevice: isFromDevice)
        for isInCharge in [true, false, true, false] {
            mac.keeper.isDeviceInCharge = isInCharge
            if isInCharge { try mac.keeper.raise(.animation, accent: "") }
            #expect(await mac.stays(mac.log) && mac.keeper.isUp && !mac.isLocked)
        }
        mac.keeper.lock()
        #expect(await mac.comes(to: up + ["held", "held"] + lockedThenDown.dropFirst(2)) && !mac.keeper.isUp)
    }

    @Test func withTheCoverOffTheEndOfAVisitLocks() async throws {
        let mac = try covered(nil, byDevice: true)
        #expect(await mac.stays(up))
        mac.keeper.isDeviceInCharge = false
        #expect(await mac.comes(to: lockedThenDown))
    }

    @Test func turningTheCoverOffWithNobodyInChargeLocks() async throws {
        let mac = try covered()
        mac.keeper.wear(nil, accent: "")
        #expect(await mac.comes(to: lockedThenDown))
        let visited = try covered(byDevice: true)
        visited.keeper.wear(nil, accent: "")
        #expect(await visited.stays(up))
        visited.keeper.isDeviceInCharge = false
        #expect(await visited.comes(to: lockedThenDown))
    }

    @Test func turningTheCoverOffShowsTheScreensOnlyOnceTheMacIsLocked() async throws {
        let mac = try covered()
        mac.refusals = 2
        mac.keeper.wear(nil, accent: "")
        while mac.log.count < 3 { try await Task.sleep(for: .milliseconds(1)) }
        #expect(mac.cover.look == .animation && mac.cover.problem == ScreenLock.Failure.refused.explained)
        #expect(await mac.comes(to: up + ["refused", "refused", "locked", "let go", "down"]))
    }

    @Test func aCoverAskedForStaysAlsoWithTheCoverOffInSettings() async throws {
        let mac = try covered()
        mac.keeper.isDeviceInCharge = true
        try mac.keeper.raise(nil, accent: "")
        #expect(mac.cover.hidesScreens)
        mac.keeper.isDeviceInCharge = false
        #expect(await mac.stays(up + ["held"]) && mac.keeper.isUp)
        let visited = try covered(nil, byDevice: true)
        try visited.keeper.raise(.black, accent: "")
        visited.keeper.isDeviceInCharge = false
        #expect(await visited.stays(up + ["held"]) && visited.cover.look == .black)
    }

    @Test func aMacNobodyUnlockedStaysLocked() async throws {
        let mac = PaperMac()
        mac.isLocked = true
        mac.keeper.isDeviceInCharge = true
        try mac.keeper.raise(.animation, accent: "")
        #expect(await mac.stays(up), "The device can still unlock it")
        mac.keeper.isDeviceInCharge = false
        #expect(await mac.comes(to: up + ["let go", "down"]) && mac.isLocked)
    }

    @Test func aMacThatLocksItselfNeedsNoCover() async throws {
        let mac = try covered()
        mac.isLocked = true
        mac.keeper.settle()
        #expect(await mac.comes(to: up + ["let go", "down"]))
    }

    @Test func itNeverComesDownBeforeTheMacIsLocked() async throws {
        let mac = try covered()
        mac.refusals = 2
        mac.keeper.lock()
        while mac.log.count < 3 { try await Task.sleep(for: .milliseconds(1)) }
        #expect(mac.keeper.isUp && mac.cover.problem == ScreenLock.Failure.refused.explained)
        #expect(await mac.comes(to: up + ["refused", "refused", "locked", "let go", "down"]))
        #expect(mac.told == [ScreenLock.Failure.refused.explained], "Told once")
        #expect(mac.cover.problem == nil)
    }

    @Test func askedToLockItLocksAndLeavesNoCoverWithoutADevice() async throws {
        let mac = PaperMac()
        try await mac.keeper.lockNow()
        #expect(await mac.stays(["locked"]) && mac.isLocked)
        let afterATask = try covered()
        try await afterATask.keeper.lockNow()
        #expect(await afterATask.comes(to: lockedThenDown))
    }

    @Test func aDeviceThatLocksTheMacKeepsTheCoverToUnlockIt() async throws {
        for look in [Cover.Look.animation, nil] {
            let mac = try covered(look, byDevice: true)
            try await mac.keeper.lockNow()
            #expect(await mac.stays(up + ["locked"]) && mac.keeper.isUp)
            mac.keeper.isDeviceInCharge = false
            #expect(await mac.comes(to: lockedThenDown))
        }
    }

    @Test func aRefusedLockIsToldAndRaisesNoCover() async throws {
        let mac = PaperMac()
        mac.refusals = 1
        await #expect(throws: ScreenLock.Failure.refused) { try await mac.keeper.lockNow() }
        #expect(await mac.stays(["refused"]) && !mac.keeper.isUp && mac.told.isEmpty)
        let afterATask = try covered()
        afterATask.refusals = 2
        await #expect(throws: ScreenLock.Failure.refused) { try await afterATask.keeper.lockNow() }
        #expect(await afterATask.comes(to: up + ["refused", "refused", "locked", "let go", "down"]), "A cover that is up keeps trying")
        let byDevice = try covered(byDevice: true)
        byDevice.refusals = 1
        await #expect(throws: ScreenLock.Failure.refused) { try await byDevice.keeper.lockNow() }
        #expect(await byDevice.stays(up + ["refused"]) && byDevice.keeper.isUp)
    }

    @Test func aLockThatIsCalledOffLocksNothing() async throws {
        let mac = PaperMac()
        let asked = Task { try await mac.keeper.lockNow() }
        asked.cancel()
        await #expect(throws: CancellationError.self) { try await asked.value }
        #expect(await mac.stays([]) && !mac.isLocked)
    }

    @Test func aCoverThatCannotHoldTheMacGoesAgainWithoutALock() async throws {
        let mac = PaperMac()
        mac.canHold = false
        #expect(throws: Cover.Failure.self) { try mac.keeper.raise(.animation, accent: "") }
        #expect(await mac.stays(up + ["let go", "down"]) && !mac.keeper.isUp)
        (mac.canHold, mac.mayLock) = (true, false)
        #expect(throws: ScreenLock.Failure.self) { try mac.keeper.raise(.animation, accent: "") }
        mac.mayLock = true
        mac.cover.startsWithout = .noGuard("it isn’t there")
        #expect(throws: Cover.Failure.self) { try mac.keeper.raise(.animation, accent: "") }
        #expect(await mac.stays(up + ["let go", "down"]) && !mac.keeper.isUp && mac.told.isEmpty)
    }

    @Test func withADeviceACoverThatCannotHoldTheMacLocksIt() async throws {
        let mac = PaperMac()
        (mac.canHold, mac.keeper.isDeviceInCharge) = (false, true)
        #expect(throws: Cover.Failure.self) { try mac.keeper.raise(.animation, accent: "") }
        #expect(mac.keeper.isUp, "It hides the screens until the lock does")
        mac.keeper.isDeviceInCharge = false
        mac.keeper.lock()
        #expect(await mac.comes(to: lockedThenDown))
    }

    @Test func whileTheMacIsLockingOnlyADeviceTakesItOver() async throws {
        let mac = try covered()
        mac.refusals = .max
        mac.keeper.lock()
        #expect(throws: Cover.Failure.self) { try mac.keeper.raise(.animation, accent: "") }
        mac.keeper.isDeviceInCharge = true
        try mac.keeper.raise(.animation, accent: "")
        #expect(await mac.stays(mac.log) && mac.keeper.isUp)
    }

    @Test func aDeviceThatTakesOverClearsTheLockProblemAndTheNextIsToldAgain() async throws {
        let mac = try covered(), problem = ScreenLock.Failure.refused.explained
        mac.refusals = .max
        mac.keeper.lock()
        while mac.cover.problem == nil { try await Task.sleep(for: .milliseconds(1)) }
        mac.keeper.isDeviceInCharge = true
        try mac.keeper.raise(.animation, accent: "")
        #expect(await mac.stays(mac.log) && mac.cover.problem == nil && mac.told == [problem])
        mac.keeper.isDeviceInCharge = false
        mac.keeper.lock()
        while mac.cover.problem == nil { try await Task.sleep(for: .milliseconds(1)) }
        #expect(mac.told == [problem, problem])
        mac.refusals = 0
        #expect(await mac.becomes { !$0.keeper.isUp })
    }
}

extension OwnData {
    static var temporary: Self { .init(folder: .temporaryDirectory.appending(path: "samantha test \(UUID().uuidString)", directoryHint: .isDirectory)) }
}

final class PaperDefaults: UserDefaults {
    private var values: [String: Any] = [:]
    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
}

@MainActor @Suite struct CoveredAppTests {
    private func model(_ own: OwnData = .temporary, _ change: (inout Preferences.Values) -> Void = { _ in }) throws -> (AppModel, PaperMac) {
        let mac = PaperMac(), preferences = Preferences(PaperDefaults())
        preferences.values.keepsMacAwake = false
        change(&preferences.values)
        return (AppModel(try ProfileStore(builtIn: BuiltInProfiles.folder), preferences, own: own, cover: mac.keeper), mac)
    }

    private func visited(_ own: OwnData = .temporary, _ change: (inout Preferences.Values) -> Void = { _ in }) throws -> (AppModel, PaperMac) {
        let (model, mac) = try model(own, change)
        model.phoneInCharge(true)
        #expect(mac.keeper.isUp)
        return (model, mac)
    }

    @Test func aDeviceThatLeavesLeavesTheMacCovered() async throws {
        let (model, mac) = try visited()
        model.phoneInCharge(false)
        #expect(await mac.stays(up) && mac.cover.look == .animation)
        model.phoneInCharge(true)
        #expect(await mac.stays(up + ["held"]) && mac.keeper.isUp)
    }

    @Test func withTheCoverOffTheMacLocksWhenTheDeviceLeaves() async throws {
        let (model, mac) = try visited { $0.hasCover = false }
        model.phoneInCharge(false)
        #expect(await mac.comes(to: lockedThenDown))
    }

    @Test(arguments: [true, false]) func aTouchADisplayAndALostPermissionLock(_ isDeviceHere: Bool) async throws {
        for end in [{ $0.leaveCover("Someone touched this Mac, so it locked.") }, { $0.displaysChanged() }, { $0.recheckPermissions([.microphone]) }] as [(AppModel) -> Void] {
            let (model, mac) = try visited()
            model.recheckPermissions(Set(Permission.allCases))
            if !isDeviceHere { model.phoneInCharge(false) }
            end(model)
            #expect(await mac.comes(to: lockedThenDown))
        }
    }

    @Test func aDisplayThatWakesAtALockedMacLeavesTheDeviceToUnlockIt() async throws {
        let (model, mac) = try visited()
        mac.isLocked = true
        model.displaysChanged()
        #expect(await mac.stays(up) && mac.keeper.isUp && mac.cover.look == .animation)
        mac.isLocked = false
        model.displaysChanged()
        #expect(await mac.comes(to: lockedThenDown))
    }

    @Test func turningRemoteOffLocksAndForgetsThePasswordInItsOwnFolder() async throws {
        let own = OwnData.temporary, (model, mac) = try visited(own) { $0.isRemoteOn = true }
        try OwnFile.save(Data("sealed".utf8), to: own.password)
        #expect(model.remote.password.isSaved)
        model.phoneInCharge(false)
        let before = model.preferences.values
        model.preferences.values.isRemoteOn = false
        model.preferencesChanged(from: before)
        #expect(await mac.comes(to: lockedThenDown) && !model.remote.password.isSaved)
    }

    @Test func quittingLocksFirstAndWaitsWhileTheMacWontLock() async throws {
        let (model, mac) = try visited()
        #expect(model.needsTimeToQuit)
        mac.refusals = 1
        #expect(await model.quit() == false)
        #expect(mac.keeper.isUp)
        #expect(await mac.comes(to: up + ["refused", "locked", "let go", "down"]))
        #expect(await model.quit() && !model.needsTimeToQuit)
    }

    @Test func remoteStaysOnWhileTheMacWontLock() async throws {
        let (model, mac) = try visited(), helper = Process()
        (helper.executableURL, helper.arguments) = (URL(filePath: "/bin/sleep"), ["60"])
        try helper.run()
        defer { helper.terminate() }
        model.remote.helper = helper
        mac.refusals = 1
        #expect(await model.quit() == false && model.remote.isRunning)
        #expect(await mac.becomes { $0.isLocked })
        #expect(await model.quit() && !model.remote.isRunning)
    }

    @Test func anUpdateWaitsUntilTheCoverIsGone() async throws {
        let (model, mac) = try model()
        #expect(model.isFree)
        model.phoneInCharge(true)
        model.phoneInCharge(false)
        #expect(!model.isFree)
        model.leaveCover("Someone touched this Mac, so it locked.")
        #expect(await mac.comes(to: lockedThenDown) && model.isFree)
    }

    @Test func aMacThatLocksItselfIsUncoveredBehindTheLock() async throws {
        let (model, mac) = try visited()
        model.phoneInCharge(false)
        mac.isLocked = true
        model.recheckLock()
        #expect(await mac.comes(to: up + ["let go", "down"]))
    }

    @Test func aCoverAskedForKeepsItsLookAndFollowsTheSetting() async throws {
        let (model, mac) = try visited { $0.hasCover = false }
        try mac.keeper.raise(.black, accent: "")
        let before = model.preferences.values
        model.preferences.values.hasCover = true
        model.preferencesChanged(from: before)
        #expect(mac.cover.look == .animation && model.preferences.values.coverLook == .animation)
        let (other, covered) = try visited { $0.hasCover = false }
        try covered.keeper.raise(.black, accent: "")
        other.displaysChanged()
        #expect(covered.cover.look == .animation, "Cover is off in Settings, but this one was asked for")
        #expect(await covered.comes(to: up + ["held", "locked", "let go", "down"]))
    }

    @Test func askedForItComesUpWithRemoteAndTheCoverOff() async throws {
        let (model, mac) = try model { ($0.hasCover, $0.isRemoteOn, $0.coverLook) = (false, false, .black) }
        try model.coverScreens()
        #expect(await mac.stays(up) && mac.cover.look == .black)
        model.phoneInCharge(true)
        model.phoneInCharge(false)
        #expect(await mac.stays(up + ["held"]) && mac.cover.look == .black, "A device came and went")
        model.leaveCover("Someone touched this Mac, so it locked.")
        #expect(await mac.comes(to: up + ["held", "locked", "let go", "down"]))
    }

    @Test func aCoverThatCannotComeUpSaysWhyAndLocksNothing() async throws {
        let (model, mac) = try model()
        mac.canHold = false
        #expect(throws: SamanthaCore.Problem(Cover.Failure.notHeld.explained)) { try model.coverScreens() }
        #expect(await mac.stays(up + ["let go", "down"]) && !mac.isLocked)
    }

    @Test func aLockThatFailsSaysWhyAndCoversNothing() async throws {
        let (model, mac) = try model()
        mac.refusals = 1
        await #expect(throws: SamanthaCore.Problem(ScreenLock.Failure.refused.explained)) { try await model.lockMac() }
        #expect(await mac.stays(["refused"]) && !mac.keeper.isUp)
        try await model.lockMac()
        #expect(await mac.stays(["refused", "locked"]))
    }
}
