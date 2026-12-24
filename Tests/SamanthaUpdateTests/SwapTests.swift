import Foundation
import SamanthaTesting
import Synchronization
import Testing
@testable import SamanthaCore
@testable import SamanthaUpdate

@Suite struct SwapTests {
    private struct DidNotOpen: Error {}

    private func ready(_ test: (Sandbox, Ready) async throws -> Void) async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        try await test(box, try await box.prepare(box.image()))
    }

    private func swap(_ ready: Ready, close: @Sendable () async -> Void = {}, open: @Sendable (URL) async throws -> Void) async throws(Refusal) {
        try await ready.swap(open: open, close: close, within: .milliseconds(200))
    }

    @Test func theNewVersionTakesThePlaceAndTheOldOneGoesOnceItHasStarted() async throws {
        try await ready { box, ready in
            let isNew = Mutex(false)
            try await swap(ready) { place in
                #expect(SignedApp(place)?.version == "2.0.0" && SignedApp(ready.stage.app)?.version == "1.0.0")
                let found = await Updater.finishLast(at: place, version: "2.0.0")
                isNew.withLock { $0 = found }
                #expect(SignedApp(ready.stage.app)?.version == "1.0.0")
            }
            #expect(isNew.withLock { $0 } && box.version == "2.0.0" && box.isClean)
            #expect(await !Updater.finishLast(at: box.place, version: "2.0.0"))
        }
    }

    @Test(arguments: [true, false]) func aVersionThatDoesNotStartIsPutBack(opens: Bool) async throws {
        try await ready { box, ready in
            let isClosed = Mutex(false)
            await #expect(throws: Refusal.didNotStart("2.0.0", back: "1.0.0")) {
                try await swap(ready, close: { isClosed.withLock { $0 = true } }) { _ in if !opens { throw DidNotOpen() } }
            }
            #expect(isClosed.withLock { $0 } && box.version == "1.0.0" && box.isClean)
            #expect(await !Updater.finishLast(at: box.place, version: "1.0.0"))
        }
    }

    @Test func nothingIsSwappedWhileSheIsBusy() async throws {
        let box = try await Sandbox(), image = try await box.image(), asked = Mutex(0), steps = Mutex<[Updater.Step]>([])
        defer { box.remove() }
        try await box.updater(serving: FakeServer.session(.init(body: [image]))).install(Sandbox.release(image), leave: {
            #expect(box.version == "1.0.0")
            return asked.withLock { $0 += 1; return $0 > 3 }
        }, open: { place in
            #expect(asked.withLock { $0 } == 4)
            _ = await Updater.finishLast(at: place, version: "2.0.0")
        }, close: {}, step: { step in steps.withLock { if $0.last != step { $0.append(step) } } })
        #expect(box.version == "2.0.0" && box.isClean && steps.withLock { $0.suffix(3) } == [.checking, .waiting, .checking])
    }

    @Test func anUpdateCancelledWhileItWaitsLeavesNothing() async throws {
        let box = try await Sandbox(), image = try await box.image(), updater = box.updater(serving: FakeServer.session(.init(body: [image])))
        defer { box.remove() }
        let updating = Task { try await updater.install(Sandbox.release(image), leave: { withUnsafeCurrentTask { $0?.cancel() }; return false }, open: { _ in Issue.record("It opened") }, close: {}, step: { _ in }) }
        await #expect(throws: Refusal.cancelled) { try await updating.value }
        #expect(box.version == "1.0.0" && box.isClean)
    }

    @Test func aCancelThatComesTooLateChangesNothing() async throws {
        let box = try await Sandbox(), image = try await box.image(), updater = box.updater(serving: FakeServer.session(.init(body: [image])))
        defer { box.remove() }
        let updating = Task {
            try await updater.install(Sandbox.release(image), leave: { withUnsafeCurrentTask { $0?.cancel() }; return true }, open: { place in
                try await Task.sleep(for: .milliseconds(100))
                _ = await Updater.finishLast(at: place, version: "2.0.0")
            }, close: {}, step: { _ in })
        }
        await #expect(throws: Never.self) { try await updating.value }
        #expect(box.version == "2.0.0" && box.isClean)
    }

    @Test func aReadyAppChangedWhileItWaitsIsRefused() async throws {
        try await ready { box, ready in
            try Data("other".utf8).write(to: ready.stage.app.appending(path: "Contents/Resources/words.txt"))
            await #expect(throws: Refusal.notHers) { try await swap(ready) { _ in Issue.record("It opened") } }
            #expect(box.version == "1.0.0" && box.isClean)
        }
    }

    @Test func aVersionTheUserPutThereMeanwhileStays() async throws {
        try await ready { box, ready in
            try FileManager.default.removeItem(at: box.place)
            try await Sandbox.make(box.place, version: "3.0.0")
            await #expect(throws: Refusal.replaced) { try await swap(ready) { _ in Issue.record("It opened") } }
            #expect(box.version == "3.0.0" && box.isClean)
        }
    }

    @Test func thereIsAWholeAppAtEveryMomentOfTheExchange() async throws {
        try await ready { box, ready in
            let place = box.place, isDone = Mutex(false), seen = Mutex((looks: 0, missing: 0))
            defer { isDone.withLock { $0 = true } }
            Thread.detachNewThread {
                while !isDone.withLock({ $0 }) {
                    let isWhole = access(place.appending(path: "Contents/MacOS/Samantha").path, X_OK) == 0
                    seen.withLock { $0 = ($0.looks + 1, $0.missing + (isWhole ? 0 : 1)) }
                }
            }
            var exchanges = 0
            while exchanges < 500 || exchanges % 2 == 1 || seen.withLock({ $0.looks }) < 500 {
                try ready.stage.exchange()
                exchanges += 1
            }
            #expect(seen.withLock { $0.missing } == 0 && box.version == "1.0.0")
        }
    }

    enum Cut: CaseIterable { case downloading, imageOpen, announced, exchanged, started, putBack }

    @Test(arguments: Cut.allCases) func cutShortAtAnyStepAWholeAppStaysAndTheRestIsTidiedUp(cut: Cut) async throws {
        let box = try await Sandbox(), files = FileManager.default
        defer { box.remove() }
        let image = try await box.image()
        do {
            let stage = try await box.prepare(image).stage
            switch cut {
            case .downloading:
                try files.removeItem(at: stage.app)
                try image.prefix(1_000).write(to: stage.image.appendingPathExtension("part"))
            case .imageOpen:
                try image.write(to: stage.image)
                try await Sandbox.run("/usr/bin/hdiutil", "attach", stage.image.path, "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", stage.opening.path)
                #expect(files.fileExists(atPath: stage.opening.appending(path: "Samantha.app").path))
            case .announced: try stage.announce("2.0.0")
            case .exchanged, .started, .putBack:
                try stage.announce("2.0.0")
                try stage.exchange()
                if cut == .started { files.createFile(atPath: stage.folder.appending(path: "started").path, contents: nil) }
                if cut == .putBack { try stage.exchange() }
            }
        }
        let version = try #require(box.version), isNew = [.exchanged, .started].contains(cut)
        #expect(version == (isNew ? "2.0.0" : "1.0.0"))
        await #expect(throws: Never.self) { try await box.installed().accept(box.place, as: AppVersion(version)!) }
        #expect(await Updater.finishLast(at: box.place, version: version) == isNew)
        #expect(box.isClean)
        if !isNew { try await box.prepare(image).discard() }
    }

    @Test func aFolderLeftByAnInterruptedUpdateDoesNotStopTheNextOne() async throws {
        let box = try await Sandbox()
        defer { box.remove() }
        let image = try await box.image()
        do { try Data("left".utf8).write(to: try await box.prepare(image).stage.folder.appending(path: "left")) }
        let ready = try await box.prepare(image)
        #expect(!FileManager.default.fileExists(atPath: ready.stage.folder.appending(path: "left").path))
        await ready.discard()
    }
}
