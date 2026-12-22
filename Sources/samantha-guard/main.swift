import Foundation
import SamanthaControl

@MainActor final class Heartbeat {
    static let longest = Duration.seconds(4)
    private var last = ContinuousClock.now

    func beat() { last = .now }
    var hasStopped: Bool { .now - last > Self.longest }
}

func lockAndEnd() -> Never {
    ScreenLock.lock()
    exit(0)
}

let parent = getppid()
if parent == 1 { lockAndEnd() }
let heartbeat = Heartbeat()
let ended = DispatchSource.makeProcessSource(identifier: parent, eventMask: .exit, queue: .main)
ended.setEventHandler { lockAndEnd() }
ended.resume()
Thread.detachNewThread {
    while true {
        let received = FileHandle.standardInput.availableData
        if received.isEmpty { lockAndEnd() }
        if received.contains(UInt8(ascii: "d")) { exit(0) }
        DispatchQueue.main.async { MainActor.assumeIsolated { heartbeat.beat() } }
    }
}
let check = DispatchSource.makeTimerSource(queue: .main)
check.schedule(deadline: .now() + 1, repeating: 0.5)
check.setEventHandler {
    MainActor.assumeIsolated {
        guard heartbeat.hasStopped else { return }
        kill(parent, SIGKILL)
        lockAndEnd()
    }
}
check.resume()
dispatchMain()
