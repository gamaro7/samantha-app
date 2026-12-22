import Foundation

@MainActor
final class KeepAwake {
    private var activity: (any NSObjectProtocol)?

    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            activity.map(ProcessInfo.processInfo.endActivity)
            activity = isOn ? ProcessInfo.processInfo.beginActivity(options: .idleSystemSleepDisabled, reason: "Keep this Mac awake") : nil
        }
    }
}
