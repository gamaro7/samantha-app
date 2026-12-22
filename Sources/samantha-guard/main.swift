import Foundation
import SamanthaControl

@MainActor final class Watch {
    private static let longest = Duration.seconds(4)
    private var last = SuspendingClock.now, isLocking = false

    func beat() { last = .now }
    var hasStopped: Bool { .now - last > Self.longest }

    func lockAndEnd() {
        guard !isLocking else { return }
        isLocking = true
        Task {
            try? await ScreenLock.lock()
            exit(0)
        }
    }
}

let parent = getppid()
let watch = Watch()
let ended = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
ended.setEventHandler { MainActor.assumeIsolated { watch.lockAndEnd() } }
ended.resume()
if parent == 1 { watch.lockAndEnd() }
Thread.detachNewThread {
    while true {
        let received = FileHandle.standardInput.availableData
        if received.contains(UInt8(ascii: "d")) { exit(0) }
        DispatchQueue.main.async { MainActor.assumeIsolated { received.isEmpty ? watch.lockAndEnd() : watch.beat() } }
        if received.isEmpty { return }
    }
}
let check = DispatchSource.makeTimerSource(queue: .main)
check.schedule(deadline: .now() + 1, repeating: 0.5)
check.setEventHandler {
    MainActor.assumeIsolated {
        guard watch.hasStopped else { return }
        kill(parent, SIGKILL)
        watch.lockAndEnd()
    }
}
check.resume()
dispatchMain()
