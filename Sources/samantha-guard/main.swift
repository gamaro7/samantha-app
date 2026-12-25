import Foundation
import SamanthaControl

let guardian = LockGuard(watching: getppid(), hearing: .standardInput, lock: ScreenLock.lock, end: { exit(0) })
dispatchMain()
