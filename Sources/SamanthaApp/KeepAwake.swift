import Foundation

@MainActor
final class KeepAwake {
    private var activity: (any NSObjectProtocol)?
    private let reason: String

    init(_ reason: String) { self.reason = reason }

    var isOn = false { didSet { if isOn != oldValue { hold() } } }
    var keepsDisplayOn = true { didSet { if keepsDisplayOn != oldValue { hold() } } }

    private func hold() {
        let before = activity
        activity = isOn ? ProcessInfo.processInfo.beginActivity(options: keepsDisplayOn ? [.idleSystemSleepDisabled, .idleDisplaySleepDisabled] : .idleSystemSleepDisabled, reason: reason) : nil
        before.map(ProcessInfo.processInfo.endActivity)
    }
}
